//  LeaveFeedbackViewController.m
//  Pure Pets — native, optional exit feedback.
#import "LeaveFeedbackViewController.h"
#import "PPFormEngine.h"
#import "PPDesignTokens.h"
#import <Pure_Pets-Swift.h>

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
@property (nonatomic, strong) UIView *symbolPlate;
- (instancetype)initWithReason:(NSString *)reason icon:(NSString *)icon;
- (void)renderSelection:(BOOL)selected;
@end

@implementation PPExitReasonControl
- (instancetype)initWithReason:(NSString *)reason icon:(NSString *)icon {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    self.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.layer.cornerRadius = PPCornerSmall;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 1;
    self.symbolPlate = [UIView new];
    self.symbolPlate.layer.cornerRadius = PPCornerSmall;
    self.symbolPlate.layer.cornerCurve = kCACornerCurveContinuous;
    self.symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:icon
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium]]];
    self.symbol.contentMode = UIViewContentModeScaleAspectFit;
    self.symbol.translatesAutoresizingMaskIntoConstraints = NO;
    [self.symbolPlate addSubview:self.symbol];
    [NSLayoutConstraint activateConstraints:@[
        [self.symbolPlate.widthAnchor constraintEqualToConstant:36],
        [self.symbolPlate.heightAnchor constraintEqualToConstant:36],
        [self.symbol.centerXAnchor constraintEqualToAnchor:self.symbolPlate.centerXAnchor],
        [self.symbol.centerYAnchor constraintEqualToAnchor:self.symbolPlate.centerYAnchor],
        [self.symbol.widthAnchor constraintEqualToConstant:22],
        [self.symbol.heightAnchor constraintEqualToConstant:22]
    ]];
    self.reasonLabel = PPExitLabel(reason, 16, UIFontTextStyleBody, NO, UIColor.ppTextPrimary);
    self.indicator = [UIImageView new];
    self.indicator.contentMode = UIViewContentModeScaleAspectFit;
    [self.indicator.widthAnchor constraintEqualToConstant:22].active = YES;
    [self.indicator.heightAnchor constraintEqualToConstant:22].active = YES;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[self.symbolPlate, self.reasonLabel, self.indicator]];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = PPSpaceMD;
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
    [self renderSelection:NO];
    return self;
}
- (void)renderSelection:(BOOL)selected {
    self.selected = selected;
    self.backgroundColor = selected ? UIColor.ppSoftRose : UIColor.ppSurface;
    self.symbolPlate.backgroundColor = selected ? UIColor.ppSurface : UIColor.ppSecondarySurface;
    self.symbol.tintColor = selected ? UIColor.ppAccentText : UIColor.ppTextSecondary;
    self.reasonLabel.textColor = selected ? UIColor.ppAccentText : UIColor.ppTextPrimary;
    self.indicator.image = [UIImage systemImageNamed:selected ? @"checkmark.circle.fill" : @"circle"];
    self.indicator.tintColor = selected ? UIColor.ppAccentText : UIColor.ppTextSecondary;
    UIColor *border = selected ? UIColor.ppAccentText : UIColor.ppSurfaceBorder;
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
@property (nonatomic, strong) UIStackView *actionStack;
@property (nonatomic, strong) UILabel *errorLabel;
@property (nonatomic, assign) BOOL isSigningOut;
@end

@implementation LeaveFeedbackViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.ppBackground;
    self.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.selectedReasonIndex = -1;
    self.reasons = @[kLang(@"reason_toomany_notifications"), kLang(@"reason_not_useful"),
        kLang(@"reason_temp_break"), kLang(@"reason_other")];
    [self pp_buildUI];
    [self pp_render];
}

- (UIView *)pp_header {
    UIView *plate = [UIView new];
    plate.backgroundColor = UIColor.ppSoftRose;
    plate.layer.cornerRadius = PPCorner16;
    plate.layer.cornerCurve = kCACornerCurveContinuous;
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"rectangle.portrait.and.arrow.right"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:27 weight:UIImageSymbolWeightMedium]]];
    icon.tintColor = UIColor.ppAccentText;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    [plate addSubview:icon];
    [NSLayoutConstraint activateConstraints:@[
        [plate.widthAnchor constraintEqualToConstant:56],
        [plate.heightAnchor constraintEqualToConstant:56],
        [icon.centerXAnchor constraintEqualToAnchor:plate.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:plate.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:32],
        [icon.heightAnchor constraintEqualToConstant:32]
    ]];
    plate.isAccessibilityElement = NO;
    icon.isAccessibilityElement = NO;
    UILabel *title = PPExitLabel(kLang(@"logout_feedback_heading"), 24, UIFontTextStyleTitle2, YES, UIColor.ppTextPrimary);
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *subtitle = PPExitLabel(kLang(@"logout_feedback_optional"), 14, UIFontTextStyleSubheadline, NO, UIColor.ppTextSecondary);
    UIStackView *copy = PPExitStack(@[title, subtitle], PPSpaceXS);
    UIStackView *header = PPExitStack(@[plate, copy], PPSpaceMD);
    header.alignment = UIStackViewAlignmentLeading;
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
    style.fieldBackgroundColor = UIColor.ppSurface;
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

- (UIButton *)pp_buttonWithTitle:(NSString *)title primary:(BOOL)primary action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    config.attributedTitle = [[NSAttributedString alloc] initWithString:title
        attributes:@{NSFontAttributeName:PPExitFont(17, UIFontTextStyleHeadline, YES)}];
    config.baseForegroundColor = primary ? UIColor.whiteColor : UIColor.ppTextPrimary;
    config.background.backgroundColor = primary ? UIColor.ppPrimary : UIColor.ppSecondarySurface;
    config.background.cornerRadius = PPCornerSmall;
    config.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    config.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceSM, PPSpaceMD, PPSpaceSM);
    config.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    button.configuration = config;
    button.titleLabel.numberOfLines = 0;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG].active = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)pp_buildUI {
    self.scrollView = [UIScrollView new];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.alwaysBounceVertical = YES;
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
    self.errorLabel = PPExitLabel(@"", 14, UIFontTextStyleFootnote, NO, UIColor.ppError);
    self.errorLabel.hidden = YES;
    UIStackView *content = PPExitStack(@[[self pp_header], PPExitStack(controls, PPSpaceSM),
        self.feedbackForm, self.errorLabel], PPSpaceBase);
    [self.scrollView addSubview:content];

    self.logoutButton = [self pp_buttonWithTitle:kLang(@"logout") primary:YES action:@selector(logoutTapped)];
    self.logoutButton.accessibilityIdentifier = @"logout.confirm";
    self.cancelButton = [self pp_buttonWithTitle:kLang(@"Cancel") primary:NO action:@selector(cancelTapped)];
    self.cancelButton.accessibilityIdentifier = @"logout.cancel";
    self.actionStack = PPExitStack(@[self.logoutButton, self.cancelButton], PPSpaceSM);
    self.actionStack.axis = UILayoutConstraintAxisHorizontal;
    self.actionStack.distribution = UIStackViewDistributionFillEqually;
    [self.view addSubview:self.actionStack];

    [NSLayoutConstraint activateConstraints:@[
        [self.scrollView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:self.actionStack.topAnchor constant:-PPSpaceSM],
        [content.topAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.topAnchor constant:PPSpaceBase],
        [content.leadingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.leadingAnchor constant:PPScreenMargin],
        [content.trailingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.trailingAnchor constant:-PPScreenMargin],
        [content.bottomAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.bottomAnchor constant:-PPSpaceBase],
        [content.widthAnchor constraintEqualToAnchor:self.scrollView.frameLayoutGuide.widthAnchor constant:-2 * PPScreenMargin],
        [self.actionStack.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:PPScreenMargin],
        [self.actionStack.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-PPScreenMargin],
        [self.actionStack.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor constant:-PPSpaceSM]
    ]];
    [self pp_adaptActions];
}

- (void)pp_adaptActions {
    self.actionStack.axis = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory)
        ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
}
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (self.isViewLoaded) [self pp_adaptActions];
}
- (void)pp_render {
    for (PPExitReasonControl *control in self.reasonControls) {
        [control renderSelection:control.tag == self.selectedReasonIndex];
        control.enabled = !self.isSigningOut;
    }
    self.logoutButton.enabled = !self.isSigningOut;
    self.cancelButton.enabled = !self.isSigningOut;
    self.modalInPresentation = self.isSigningOut;
    [self.feedbackForm setFieldEnabled:!self.isSigningOut identifier:@"logout.feedback"];
    UIButtonConfiguration *config = self.logoutButton.configuration;
    config.showsActivityIndicator = self.isSigningOut;
    self.logoutButton.configuration = config;
}
- (void)reasonTapped:(PPExitReasonControl *)sender {
    if (self.isSigningOut) return;
    self.selectedReasonIndex = sender.tag;
    [self.customReasonField resignFirstResponder];
    [self pp_render];
}
- (BOOL)textView:(UITextView *)textView shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text {
    if ([text isEqualToString:@"\n"]) { [textView resignFirstResponder]; return NO; }
    return YES;
}
- (void)textViewDidBeginEditing:(UITextView *)textView {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.view layoutIfNeeded];
        CGRect rect = [textView convertRect:textView.bounds toView:self.scrollView];
        [self.scrollView scrollRectToVisible:rect animated:!UIAccessibilityIsReduceMotionEnabled()];
    });
}
- (void)cancelTapped {
    if (!self.isSigningOut) [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)logoutTapped {
    if (self.isSigningOut) return;
    [self.view endEditing:YES];
    NSString *selectedReason = self.selectedReasonIndex >= 0 ? self.reasons[self.selectedReasonIndex] : @"";
    NSString *typedReason = [self.feedbackForm valueForIdentifier:@"logout.feedback"];
    NSString *finalReason = typedReason.length > 0 ? typedReason : selectedReason;
    // Existing feedback is local-only; avoid putting user-entered text in logs.
    NSLog(@"User logout feedback provided: %@", finalReason.length ? @"YES" : @"NO");
    self.isSigningOut = YES;
    self.errorLabel.hidden = YES;
    [self pp_render];
    [UserManager.sharedManager signOutCurrentUserWithCompletion:^(NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                self.isSigningOut = NO;
                self.errorLabel.text = kLang(@"SomethingWentWrong");
                self.errorLabel.hidden = NO;
                [self pp_render];
                UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, self.errorLabel.text);
                [self.view layoutIfNeeded];
                [self.scrollView scrollRectToVisible:[self.errorLabel convertRect:self.errorLabel.bounds toView:self.scrollView]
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
