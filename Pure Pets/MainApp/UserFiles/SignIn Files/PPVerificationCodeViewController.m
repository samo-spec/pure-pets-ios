//
//  PPVerificationPromptViewController 2.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 18/11/2025.
//

#import "PPVerificationCodeViewController.h"
#import "Language.h"
#import "PPAuthScaffoldView.h"
#import "PPAlertHelper.h"
@import FirebaseAuth;

#if DEBUG
#define PPVerificationLog(...) NSLog(__VA_ARGS__)
#else
#define PPVerificationLog(...)
#endif

static NSString *PPVerificationSafeUIDForLog(FIRUser * _Nullable user) {
    NSString *uid = user.uid ?: @"";
    if (uid.length == 0) {
        return @"<none>";
    }
    if (uid.length <= 6) {
        return [NSString stringWithFormat:@"<len=%lu>", (unsigned long)uid.length];
    }
    return [NSString stringWithFormat:@"...%@ (len=%lu)",
            [uid substringFromIndex:uid.length - 6],
            (unsigned long)uid.length];
}

@interface PPVerificationCodeViewController () <UITextFieldDelegate, UIGestureRecognizerDelegate, UIAdaptivePresentationControllerDelegate>

@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIView *onboardingTopBar;
@property (nonatomic, strong) UIButton *navigationBackButton;
@property (nonatomic, strong) UIStackView *cardView;
@property (nonatomic, strong) UIImageView *messenger;
@property (nonatomic, strong) NSLayoutConstraint *messengerHeight;
@property (nonatomic, strong) UIStackView *destinationRow;
@property (nonatomic, strong) UIView *digitCaret;
@property (nonatomic, strong) UIButton *changeNumberButton;

@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *instructionLabel;

@property (nonatomic, strong) UITextField *codeField;
@property (nonatomic, strong) UIStackView *digitStackView;
@property (nonatomic, strong) NSMutableArray<UIView *> *digitViews;
@property (nonatomic, strong) NSMutableArray<UILabel *> *digitLabels;

@property (nonatomic, strong) UIButton *continueButton;
@property (nonatomic, strong) UIButton *resendButton;

@property (nonatomic, assign) NSInteger remainingSeconds;
@property (nonatomic, assign) NSTimeInterval resendDeadline;
@property (nonatomic, strong) NSTimer *timer;

@property (nonatomic, copy) NSString *phone;
@property (nonatomic, assign) BOOL isVerifyingCode;
@property (nonatomic, assign) BOOL isRequestingResend;
@property (nonatomic, assign) BOOL showingCodeError;
@property (nonatomic, assign) CGFloat previousViewportHeight;
@property (nonatomic, assign) BOOL didAnimateEntrance;
@property (nonatomic, copy, nullable) NSString *pendingAutomaticSubmissionCode;

@end

@implementation PPVerificationCodeViewController

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
       shouldReceiveTouch:(UITouch *)touch {

    // Don't block touches on buttons or text fields
    if ([touch.view isKindOfClass:[UIControl class]]) {
        return NO;
    }
    if ([touch.view isKindOfClass:[UITextField class]]) {
        return NO;
    }

    return YES;
}


- (instancetype)initWithPhone:(NSString *)phone {
    self = [super init];
    if (self) {
        _phone = phone;
        _remainingSeconds = 30;
        PPVerificationLog(@"[Auth][OTP] Controller initialized | phoneLength=%lu", (unsigned long)phone.length);
    }
    return self;
}

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    PPVerificationLog(@"[Auth][OTP] viewDidLoad | phoneLength=%lu | navVC=%@ | presentingVC=%@",
                      (unsigned long)self.phone.length,
                      NSStringFromClass(self.navigationController.class),
                      NSStringFromClass(self.presentingViewController.class));
    self.edgesForExtendedLayout = UIRectEdgeAll;
    self.extendedLayoutIncludesOpaqueBars = YES;
    self.modalInPresentation = (self.navigationController == nil);
    self.presentationController.delegate = self;
    self.navigationItem.hidesBackButton = YES;
    [self pp_configureNavigationChrome];

    [self setupScroll];
    [self setupCard];
    [self setupTexts];
    [self setupOTPField];
    [self setupButtons];
    [self setupConstraints];

    if (self.onResendRequested) [self startTimer];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.cardView.alpha = 1.0;
    PPVerificationLog(@"[Auth][OTP] viewWillAppear | animated=%d", animated);
    [self pp_configureNavigationChrome];
    [self animateVerificationEntranceIfNeeded];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    PPVerificationLog(@"[Auth][OTP] viewDidAppear");
    self.modalInPresentation = (self.navigationController == nil);
    self.presentationController.delegate = self;
    [self.codeField becomeFirstResponder];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    PPVerificationLog(@"[Auth][OTP] viewWillDisappear");
}

- (void)dealloc {
    PPVerificationLog(@"[Auth][OTP] dealloc");
    [self.timer invalidate];
    self.timer = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)presentationControllerShouldDismiss:(UIPresentationController *)presentationController {
    return NO;
}

#pragma mark - Setup UI

- (void)setupScroll {
    self.scrollView = [UIScrollView new];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    [self.view addSubview:self.scrollView];
}

- (void)setupCard {
    self.cardView = [UIStackView new];
    self.cardView.axis = UILayoutConstraintAxisVertical;
    self.cardView.spacing = PPSpaceMD;
    self.cardView.translatesAutoresizingMaskIntoConstraints = NO;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(focusField)];
    tap.delegate = self;
    tap.cancelsTouchesInView = NO;
    [self.cardView addGestureRecognizer:tap];
    [self.scrollView addSubview:self.cardView];
}

- (void)setupTexts {
    self.messenger = [PPAuthScaffoldView onboardingArtwork:@"PPAuthPaperMessenger"];
    self.messengerHeight = [self.messenger.heightAnchor constraintEqualToConstant:116];
    self.messengerHeight.active = YES;
    [self.cardView addArrangedSubview:self.messenger];
    [self.cardView setCustomSpacing:PPSpaceBase afterView:self.messenger];

    self.titleLabel = [PPAuthScaffoldView onboardingLabel:kLang(@"auth_onboard_enter") size:31 bold:YES];
    [self.cardView addArrangedSubview:self.titleLabel];
    [self.cardView setCustomSpacing:PPSpaceBase afterView:self.titleLabel];

    self.subtitleLabel = [PPAuthScaffoldView onboardingLabel:[PPAuthScaffoldView displayPhone:self.phone] size:18 bold:YES];
    self.subtitleLabel.accessibilityLabel = [NSString stringWithFormat:kLang(@"verification_sent_to"), self.subtitleLabel.text];
    self.changeNumberButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.changeNumberButton setTitle:kLang(@"Edit") forState:UIControlStateNormal];
    self.changeNumberButton.accessibilityLabel = kLang(@"auth_change_number");
    [PPAuthScaffoldView styleOnboardingLink:self.changeNumberButton];
    [self.changeNumberButton addTarget:self action:@selector(didTapBack) forControlEvents:UIControlEventTouchUpInside];
    [self.changeNumberButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.changeNumberButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    self.destinationRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.subtitleLabel, self.changeNumberButton]];
    self.destinationRow.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.destinationRow.alignment = UIStackViewAlignmentCenter;
    self.destinationRow.spacing = PPSpaceSM;
    self.destinationRow.layoutMarginsRelativeArrangement = YES;
    self.destinationRow.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceBase, PPSpaceMD, PPSpaceBase);
    self.destinationRow.backgroundColor = UIColor.secondarySystemBackgroundColor;
    self.destinationRow.layer.cornerRadius = PPCorner16;
    self.destinationRow.layer.cornerCurve = kCACornerCurveContinuous;
    self.destinationRow.clipsToBounds = YES;
    [self.cardView addArrangedSubview:self.destinationRow];
    [self.cardView setCustomSpacing:PPSpaceBase afterView:self.destinationRow];
    self.instructionLabel = [PPAuthScaffoldView onboardingLabel:kLang(@"auth_onboard_auto") size:15 bold:NO];
}

- (void)pp_configureNavigationChrome {
    [PPAuthScaffoldView configureOnboardingNavigation:self step:2];
    if (!self.navigationBackButton) {
        UIButton *back = [UIButton buttonWithType:UIButtonTypeSystem];
        UIImageSymbolConfiguration *symbol = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightBold];
        [back setImage:[UIImage systemImageNamed:@"chevron.backward" withConfiguration:symbol] forState:UIControlStateNormal];
        [back addTarget:self action:@selector(didTapBack) forControlEvents:UIControlEventTouchUpInside];
        [PPAuthScaffoldView styleOnboardingLink:back];
        back.accessibilityIdentifier = @"pp.auth.navigation.back";
        back.accessibilityLabel = kLang(@"Back");
        self.navigationBackButton = back;
    }
    if (self.navigationController) {
        self.navigationItem.leftBarButtonItem = [PPAuthScaffoldView standaloneNavigationItemWithButton:self.navigationBackButton];
    } else if (!self.onboardingTopBar) {
        UIView *bar = [UIView new];
        bar.translatesAutoresizingMaskIntoConstraints = NO;
        bar.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
        UIView *progress = [PPAuthScaffoldView onboardingProgressForStep:2];
        progress.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:bar];
        [bar addSubview:progress];
        [bar addSubview:self.navigationBackButton];
        [NSLayoutConstraint activateConstraints:@[
            [bar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
            [bar.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
            [bar.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
            [bar.heightAnchor constraintEqualToConstant:44],
            [progress.centerXAnchor constraintEqualToAnchor:bar.centerXAnchor],
            [progress.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
            [self.navigationBackButton.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:PPSpaceXL],
            [self.navigationBackButton.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor]
        ]];
        self.onboardingTopBar = bar;
    }
}

- (void)setupOTPField {
    self.codeField = [[UITextField alloc] init];
     
    self.codeField.textContentType = UITextContentTypeOneTimeCode;
    self.codeField.keyboardType = UIKeyboardTypeNumberPad;
    self.codeField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.codeField.spellCheckingType = UITextSpellCheckingTypeNo;
    self.codeField.smartInsertDeleteType = UITextSmartInsertDeleteTypeNo;
    self.codeField.tintColor = UIColor.clearColor;
    self.codeField.textAlignment = NSTextAlignmentLeft;
    self.codeField.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    self.codeField.font = [GM MidFontWithSize:24] ?: [UIFont monospacedDigitSystemFontOfSize:24 weight:UIFontWeightMedium];
    self.codeField.delegate = self;
    self.codeField.textColor = UIColor.clearColor;
    self.codeField.accessibilityLabel = kLang(@"auth_onboard_code_field");
    self.codeField.accessibilityIdentifier = @"pp.auth.otpField";
    self.codeField.layer.cornerRadius = 12;
    self.codeField.backgroundColor = UIColor.clearColor;
    self.codeField.clipsToBounds = YES;
    [self.codeField addTarget:self action:@selector(codeChanged:) forControlEvents:UIControlEventEditingChanged];
    self.codeField.translatesAutoresizingMaskIntoConstraints = NO;

    self.digitViews = [NSMutableArray array];
    self.digitLabels = [NSMutableArray array];
    self.digitStackView = [[UIStackView alloc] init];
    self.digitStackView.translatesAutoresizingMaskIntoConstraints = NO;
    self.digitStackView.axis = UILayoutConstraintAxisHorizontal;
    self.digitStackView.spacing = PPSpaceSM;
    self.digitStackView.accessibilityElementsHidden = YES;
    self.digitCaret = [UIView new];
    self.digitCaret.backgroundColor = [PPAuthScaffoldView onboardingTint];
    self.digitCaret.userInteractionEnabled = NO;
    self.digitStackView.distribution = UIStackViewDistributionFillEqually;
    self.digitStackView.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;

    for (NSInteger index = 0; index < 6; index++) {
        UIView *digitView = [[UIView alloc] init];
        digitView.translatesAutoresizingMaskIntoConstraints = NO;
        digitView.layer.cornerCurve = kCACornerCurveContinuous;
        digitView.layer.cornerRadius = PPCornerSmall;
        [digitView.heightAnchor constraintEqualToConstant:58].active = YES;

        UILabel *digitLabel = [[UILabel alloc] init];
        digitLabel.translatesAutoresizingMaskIntoConstraints = NO;
        UIFont *digitBaseFont = [GM boldFontWithSize:27] ?: [UIFont monospacedDigitSystemFontOfSize:25 weight:UIFontWeightSemibold];
        digitLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle2]
            scaledFontForFont:digitBaseFont maximumPointSize:34];
        digitLabel.adjustsFontForContentSizeCategory = YES;
        digitLabel.textAlignment = NSTextAlignmentCenter;
        digitLabel.textColor = UIColor.labelColor;
        [digitView addSubview:digitLabel];

        [NSLayoutConstraint activateConstraints:@[
            [digitLabel.centerXAnchor constraintEqualToAnchor:digitView.centerXAnchor],
            [digitLabel.centerYAnchor constraintEqualToAnchor:digitView.centerYAnchor]
        ]];

        [self.digitViews addObject:digitView];
        [self.digitLabels addObject:digitLabel];
        [self.digitStackView addArrangedSubview:digitView];
    }

    // A single editable field retains native AutoFill, paste and VoiceOver behavior.
    UIView *entry = [UIView new];
    [entry addSubview:self.digitStackView];
    [entry addSubview:self.codeField];
    [self.cardView addArrangedSubview:entry];
    [self.cardView addArrangedSubview:self.instructionLabel];
    [self.cardView setCustomSpacing:PPSpaceLG afterView:self.instructionLabel];
    for (UIView *view in @[self.digitStackView, self.codeField]) {
        [NSLayoutConstraint activateConstraints:@[
            [view.topAnchor constraintEqualToAnchor:entry.topAnchor],
            [view.bottomAnchor constraintEqualToAnchor:entry.bottomAnchor],
            [view.leadingAnchor constraintEqualToAnchor:entry.leadingAnchor],
            [view.trailingAnchor constraintEqualToAnchor:entry.trailingAnchor]
        ]];
    }
    [self refreshDigitBoxesAnimated:NO];
}

- (void)setupButtons {
    self.continueButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.continueButton.accessibilityIdentifier = @"pp.auth.verify";
    [PPAuthScaffoldView styleOnboardingAction:self.continueButton title:kLang(@"auth_onboard_verify") enabled:NO loading:NO];
    [PPAuthScaffoldView addPressMotionToControl:self.continueButton];
    [self.continueButton addTarget:self action:@selector(didTapContinue) forControlEvents:UIControlEventTouchUpInside];
    [self.continueButton.heightAnchor constraintGreaterThanOrEqualToConstant:54].active = YES;
    [self.cardView addArrangedSubview:self.continueButton];
    self.resendButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.resendButton.enabled = NO;
    self.resendButton.hidden = self.onResendRequested == nil;
    [self.resendButton addTarget:self action:@selector(didTapResend) forControlEvents:UIControlEventTouchUpInside];
    if (!self.resendButton.hidden) {
        [PPAuthScaffoldView styleOnboardingLink:self.resendButton];
        [self.cardView addArrangedSubview:self.resendButton];
    }
}

- (void)setupConstraints {
    UILayoutGuide *content = self.scrollView.contentLayoutGuide;
    UILayoutGuide *frame = self.scrollView.frameLayoutGuide;
    NSLayoutConstraint *width = [self.cardView.widthAnchor constraintEqualToAnchor:frame.widthAnchor constant:-2 * PPSpaceXL];
    width.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        [self.scrollView.topAnchor constraintEqualToAnchor:(self.onboardingTopBar ? self.onboardingTopBar.bottomAnchor : self.view.safeAreaLayoutGuide.topAnchor)],
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor],
        [content.widthAnchor constraintEqualToAnchor:frame.widthAnchor],
        [self.cardView.topAnchor constraintEqualToAnchor:content.topAnchor constant:PPSpaceSM],
        [self.cardView.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-PPSpaceBase],
        [self.cardView.centerXAnchor constraintEqualToAnchor:frame.centerXAnchor],
        [self.cardView.widthAnchor constraintLessThanOrEqualToConstant:440.0],
        width
    ]];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat available = CGRectGetHeight(self.scrollView.bounds);
    BOOL large = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    CGFloat required = [self.subtitleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)].width
                     + MAX(PPButtonHeightSM, self.changeNumberButton.intrinsicContentSize.width)
                     + PPSpaceSM + self.destinationRow.directionalLayoutMargins.leading
                     + self.destinationRow.directionalLayoutMargins.trailing;
    BOOL wrap = large || required > CGRectGetWidth(self.cardView.bounds);
    UILayoutConstraintAxis axis = wrap ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    if (self.destinationRow.axis != axis) {
        self.destinationRow.axis = axis;
        self.destinationRow.alignment = wrap ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
        self.destinationRow.spacing = wrap ? 0 : PPSpaceSM;
    }
    CGFloat height = MAX(52, MIN(172, available - (wrap ? 410 : 360)));
    if (large) height = MIN(height, 68);
    BOOL shortLayout = available < 380 && !large;
    if (self.instructionLabel.hidden != shortLayout && !self.showingCodeError) {
        self.instructionLabel.hidden = shortLayout;
    }
    if (fabs(self.messengerHeight.constant - height) > 0.5) self.messengerHeight.constant = height;
    if (self.codeField.isFirstResponder && available > 0 && fabs(available - self.previousViewportHeight) > 1) {
        self.previousViewportHeight = available;
        CGRect input = [self.digitStackView convertRect:self.digitStackView.bounds toView:self.scrollView];
        [self.scrollView scrollRectToVisible:CGRectInset(input, 0, -PPSpaceMD) animated:NO];
    }
    if (self.digitCaret.superview) {
        CGRect bounds = self.digitCaret.superview.bounds;
        self.digitCaret.frame = CGRectMake(floor(CGRectGetMidX(bounds)) - 1, CGRectGetMidY(bounds) - 11, 2, 22);
    }
}

#pragma mark - OTP Logic

- (NSString *)normalizedOTPDigitsFromInput:(NSString *)rawInput {
    NSString *trimmed = [rawInput ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSCharacterSet *digitSet = [NSCharacterSet decimalDigitCharacterSet];
    NSCharacterSet *asciiDigits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"];
    NSMutableString *digits = [NSMutableString string];

    for (NSUInteger index = 0; index < trimmed.length && digits.length < 6; index++) {
        unichar ch = [trimmed characterAtIndex:index];
        if (![digitSet characterIsMember:ch]) {
            continue;
        }

        // Numeric keyboards and SMS AutoFill can supply either Arabic digit set.
        // Normalize these just like the mobile field before counting all six digits.
        if (ch >= '0' && ch <= '9') {
            [digits appendFormat:@"%C", ch];
            continue;
        }
        if ((ch >= 0x0660 && ch <= 0x0669) || (ch >= 0x06F0 && ch <= 0x06F9)) {
            [digits appendFormat:@"%c", (char)('0' + (ch & 0x0f))];
            continue;
        }
        NSString *rawDigit = [NSString stringWithFormat:@"%C", ch];
        NSString *latinDigit = [rawDigit stringByApplyingTransform:NSStringTransformToLatin reverse:NO] ?: rawDigit;
        unichar normalized = latinDigit.length > 0 ? [latinDigit characterAtIndex:0] : 0;
        if ([asciiDigits characterIsMember:normalized]) {
            [digits appendFormat:@"%C", normalized];
        }
    }

    return digits;
}

- (void)codeChanged:(UITextField *)field {
    NSString *digits = [self normalizedOTPDigitsFromInput:field.text];
    [self pp_showCodeInstruction];
    field.text = digits;

    if (digits.length > 0) {
        UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [h impactOccurred];
    }

    self.continueButton.enabled = (digits.length == 6 && !self.isVerifyingCode && !self.isRequestingResend);
    [PPAuthScaffoldView styleOnboardingAction:self.continueButton title:kLang(@"auth_onboard_verify") enabled:self.continueButton.enabled loading:NO];
    [self refreshDigitBoxesAnimated:YES];

    if (digits.length != 6) {
        self.pendingAutomaticSubmissionCode = nil;
        return;
    }

    if (self.isVerifyingCode ||
        self.isRequestingResend ||
        [self.pendingAutomaticSubmissionCode isEqualToString:digits]) {
        return;
    }

    // A one-time-code suggestion inserts all six digits in one edit event.
    // Let the visual boxes update, then submit only the current inserted code.
    self.pendingAutomaticSubmissionCode = digits;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(200 * NSEC_PER_MSEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self ||
            self.isVerifyingCode ||
            self.isRequestingResend ||
            ![self.pendingAutomaticSubmissionCode isEqualToString:self.codeField.text]) {
            return;
        }
        NSString *submittedCode = self.pendingAutomaticSubmissionCode;
        self.pendingAutomaticSubmissionCode = nil;
        PPVerificationLog(@"[Auth][OTP] Auto-submitting suggestion | length=%lu",
                          (unsigned long)submittedCode.length);
        [self verifyPhoneCode:submittedCode on:self];
    });
}

- (void)refreshDigitBoxesAnimated:(BOOL)animated {
    [self.digitCaret removeFromSuperview];
    NSUInteger length = self.codeField.text.length;
    for (NSInteger index = 0; index < self.digitViews.count; index++) {
        UIView *digitView = self.digitViews[index];
        UILabel *digitLabel = self.digitLabels[index];
        BOOL filled = (index < (NSInteger)length);
        BOOL current = (index == (NSInteger)length && length < 6);

        NSString *character = filled ? [self.codeField.text substringWithRange:NSMakeRange(index, 1)] : @"";
        BOOL newlyFilled = filled && ![digitLabel.text isEqualToString:character];
        digitLabel.text = character;
        digitLabel.isAccessibilityElement = NO;
        digitView.isAccessibilityElement = NO;
        BOOL focused = current && self.codeField.isFirstResponder;
        digitView.backgroundColor = focused ? [[PPAuthScaffoldView onboardingTint] colorWithAlphaComponent:0.08]
                                            : (filled ? UIColor.systemBackgroundColor : UIColor.secondarySystemBackgroundColor);
        digitView.layer.borderWidth = focused ? 1.8 : ((filled || UIAccessibilityDarkerSystemColorsEnabled()) ? 1.0 : 0);
        [digitView pp_setBorderColor:focused ? [PPAuthScaffoldView onboardingTint] : UIColor.separatorColor];
        if (focused) {
            [digitView addSubview:self.digitCaret];
            self.digitCaret.frame = CGRectMake(floor(CGRectGetMidX(digitView.bounds)) - 1, CGRectGetMidY(digitView.bounds) - 11, 2, 22);
        }

        if (animated && newlyFilled && !UIAccessibilityIsReduceMotionEnabled()) {
            digitView.transform = CGAffineTransformMakeScale(0.94, 0.94);
            [UIView animateWithDuration:0.20
                                  delay:0.0
                 usingSpringWithDamping:0.84
                  initialSpringVelocity:0.16
                                options:UIViewAnimationOptionCurveEaseOut
                             animations:^{
                digitView.transform = CGAffineTransformIdentity;
            } completion:nil];
        }
    }
}

- (void)didTapContinue {
    if (self.codeField.text.length == 6) {
        PPVerificationLog(@"[Auth][OTP] Manual submit | length=%lu",
                          (unsigned long)self.codeField.text.length);
        [self verifyPhoneCode:self.codeField.text on:self];
    }
}

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    [self refreshDigitBoxesAnimated:NO];
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    [self refreshDigitBoxesAnimated:NO];
}

- (void)submitCode {
    if (self.onCodeSubmitted && self.codeField.text.length == 6) {
        self.onCodeSubmitted(self.codeField.text);
    }
}

#pragma mark - Resend Timer

- (void)startTimer {
    [self.timer invalidate];
    self.timer = nil;
    self.remainingSeconds = 60;
    self.resendDeadline = NSProcessInfo.processInfo.systemUptime + self.remainingSeconds;
    self.resendButton.enabled = NO;

    [self updateTimerLabel];

    __weak typeof(self) weakSelf = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(__unused NSTimer *timer) {
        [weakSelf updateTimer];
    }];
}

- (void)updateTimer {
    self.remainingSeconds = MAX(0, (NSInteger)ceil(self.resendDeadline - NSProcessInfo.processInfo.systemUptime));

    [self updateTimerLabel];

    if (self.remainingSeconds <= 0) {
        [self.timer invalidate];
        self.timer = nil;
        self.resendButton.enabled = !self.isVerifyingCode;
        [self.resendButton setTitle:kLang(@"resend_code") forState:UIControlStateNormal];
    }
}

- (void)updateTimerLabel {
    NSString *time = [NSString stringWithFormat:@"\u2066%ld:%02ld\u2069", (long)self.remainingSeconds / 60, (long)self.remainingSeconds % 60];
    NSString *formatted = [NSString stringWithFormat:kLang(@"auth_onboard_resend"), time];
    [self.resendButton setTitle:formatted forState:UIControlStateNormal];
}

- (NSString *)pp_joinedVerificationErrorText:(NSError *)error {
    if (!error) {
        return @"";
    }

    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (error.domain.length > 0) {
        [parts addObject:error.domain];
    }
    if (error.localizedDescription.length > 0) {
        [parts addObject:error.localizedDescription];
    }
    for (id value in (error.userInfo ?: @{}).allValues) {
        if ([value isKindOfClass:NSString.class]) {
            [parts addObject:(NSString *)value];
        } else if ([value isKindOfClass:NSError.class]) {
            NSString *nested = [self pp_joinedVerificationErrorText:(NSError *)value];
            if (nested.length > 0) {
                [parts addObject:nested];
            }
        }
    }
    return [[parts componentsJoinedByString:@" "] lowercaseString];
}

- (NSError *)pp_resolvedFirebaseAuthErrorIn:(NSError *)error {
    NSError *cursor = error;
    for (NSInteger depth = 0; depth < 4 && [cursor isKindOfClass:NSError.class]; depth++) {
        if ([cursor.domain isEqualToString:FIRAuthErrorDomain]) {
            return cursor;
        }
        cursor = cursor.userInfo[NSUnderlyingErrorKey];
    }
    return nil;
}

- (NSString *)pp_localizedVerificationMessageForError:(NSError *)error fallbackKey:(NSString *)fallbackKey {
    NSError *authError = [self pp_resolvedFirebaseAuthErrorIn:error];
    NSString *joined = [self pp_joinedVerificationErrorText:error];

    if (authError) {
        switch (authError.code) {
            case FIRAuthErrorCodeTooManyRequests:
            case FIRAuthErrorCodeQuotaExceeded:
                return kLang(@"auth_phone_error_rate_limited");
            case FIRAuthErrorCodeNetworkError:
                return kLang(@"auth_network_error_message");
            case FIRAuthErrorCodeAppNotVerified:
            case FIRAuthErrorCodeMissingAppToken:
            case FIRAuthErrorCodeCaptchaCheckFailed:
                return kLang(@"auth_app_verification_failed_message");
            case FIRAuthErrorCodeInvalidPhoneNumber:
                if ([joined containsString:@"too_long"] || [joined containsString:@"too long"]) {
                    return kLang(@"auth_phone_error_too_long");
                }
                if ([joined containsString:@"too_short"] || [joined containsString:@"too short"]) {
                    return kLang(@"auth_phone_error_too_short");
                }
                return kLang(@"auth_phone_error_invalid");
            default:
                break;
        }
    }

    if ([error.domain isEqualToString:NSURLErrorDomain]) {
        return kLang(@"auth_network_error_message");
    }
    if ([joined containsString:@"too_long"] || [joined containsString:@"too long"]) {
        return kLang(@"auth_phone_error_too_long");
    }
    if ([joined containsString:@"too_short"] || [joined containsString:@"too short"]) {
        return kLang(@"auth_phone_error_too_short");
    }
    if ([joined containsString:@"invalid_phone"] || [joined containsString:@"invalid phone"]) {
        return kLang(@"auth_phone_error_invalid");
    }
    if ([joined containsString:@"quota"] ||
        [joined containsString:@"too_many"] ||
        [joined containsString:@"too many"] ||
        [joined containsString:@"rate limit"]) {
        return kLang(@"auth_phone_error_rate_limited");
    }
    if ([joined containsString:@"network"] ||
        [joined containsString:@"offline"] ||
        [joined containsString:@"connection"]) {
        return kLang(@"auth_network_error_message");
    }
    if ([joined containsString:@"app check"] ||
        [joined containsString:@"appcheck"] ||
        [joined containsString:@"app_not_verified"] ||
        [joined containsString:@"app not verified"]) {
        return kLang(@"auth_app_verification_failed_message");
    }

    NSString *fallback = fallbackKey.length > 0 ? kLang(fallbackKey) : nil;
    return fallback.length > 0 ? fallback : kLang(@"auth_error_message");
}

- (void)didTapResend {
    if (self.isRequestingResend || self.isVerifyingCode) {
        return;
    }
    
    if (!self.onResendRequested || self.remainingSeconds > 0) return;
    
    self.isRequestingResend = YES;
    self.pendingAutomaticSubmissionCode = nil;
    [self setLoadingState:NO];
    [self.timer invalidate];
    self.timer = nil;
    self.resendButton.enabled = NO;
    [self.resendButton setTitle:kLang(@"auth_sending_code_title") forState:UIControlStateNormal];
    
    __weak typeof(self) weakSelf = self;
    self.onResendRequested(^(BOOL success, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!weakSelf) {
                return;
            }
            weakSelf.isRequestingResend = NO;
            [weakSelf setLoadingState:NO];
            if (success) {
                [weakSelf pp_showCodeInstruction];
                weakSelf.codeField.text = @"";
                weakSelf.pendingAutomaticSubmissionCode = nil;
                weakSelf.continueButton.enabled = NO;
                [PPAuthScaffoldView styleOnboardingAction:weakSelf.continueButton title:kLang(@"auth_onboard_verify") enabled:NO loading:NO];
                [weakSelf refreshDigitBoxesAnimated:NO];
                [weakSelf.codeField becomeFirstResponder];
                [weakSelf startTimer];
                return;
            }
            
            weakSelf.resendButton.enabled = YES;
            [weakSelf.resendButton setTitle:kLang(@"resend_code") forState:UIControlStateNormal];
            NSString *message = [weakSelf pp_localizedVerificationMessageForError:error
                                                                      fallbackKey:@"auth_resend_code_failed_message"];
            [weakSelf showResendFailureAlertWithMessage:message];
        });
    });
}

#pragma mark - Actions

- (void)didTapBack {
    if (self.isVerifyingCode) return;
    self.pendingAutomaticSubmissionCode = nil;
    [self.codeField resignFirstResponder];
    if (self.onBackRequested) {
        self.onBackRequested();
    }
    if (self.navigationController && self.navigationController.viewControllers.firstObject != self) {
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - Focus

- (void)focusField {
    [self.codeField becomeFirstResponder];
}


- (void)showInvalidCodeAlert {
    __weak typeof(self) weakSelf = self;
    [PPAlertHelper showErrorIn:self
                         title:kLang(@"invalid_code_title")
                      subtitle:kLang(@"invalid_code_message")
                    completion:^{
        [weakSelf focusField];
    }];
}

- (void)showResendFailureAlertWithMessage:(NSString *)message {
    [PPAlertHelper showErrorIn:self
                         title:kLang(@"auth_sending_code_failed_title")
                      subtitle:message];
}

- (void)shakeCodeField {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    shake.values = @[ @(-10), @(10), @(-8), @(8), @(-5), @(5), @(0) ];
    shake.duration = 0.35;
    CALayer *targetLayer = self.digitStackView ? self.digitStackView.layer : self.cardView.layer;
    [targetLayer addAnimation:shake forKey:@"shake"];
}

- (void)hapticError {
    UINotificationFeedbackGenerator *gen = [[UINotificationFeedbackGenerator alloc] init];
    [gen notificationOccurred:UINotificationFeedbackTypeError];
}


- (void)pp_showCodeInstruction {
    if (!self.showingCodeError) return;
    self.showingCodeError = NO;
    self.codeField.accessibilityHint = nil;
    self.instructionLabel.text = kLang(@"auth_onboard_auto");
    self.instructionLabel.textColor = UIColor.ppTextSecondary;
    [self.view setNeedsLayout];
}

- (void)showInvalidCodeError {
    self.showingCodeError = YES;
    self.instructionLabel.hidden = NO;
    self.instructionLabel.text = kLang(@"auth_onboard_invalid");
    self.instructionLabel.textColor = UIColor.systemRedColor;
    self.codeField.accessibilityHint = self.instructionLabel.text;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, self.instructionLabel.text);
    [self pp_resetCodeEntry];
}

- (void)pp_resetCodeEntry {
    // haptic + shake
    [self shakeCodeField];
    UINotificationFeedbackGenerator *gen = [[UINotificationFeedbackGenerator alloc] init];
    [gen notificationOccurred:UINotificationFeedbackTypeError];

    // clear code
    self.codeField.text = @"";
    self.pendingAutomaticSubmissionCode = nil;
    self.continueButton.enabled = NO;
    [PPAuthScaffoldView styleOnboardingAction:self.continueButton title:kLang(@"auth_onboard_verify") enabled:NO loading:NO];
    [self refreshDigitBoxesAnimated:NO];

    [self.codeField becomeFirstResponder];
}

- (void)showInvalidCodeErrorWithMessage:(NSString *)message {
    [self pp_resetCodeEntry];
    NSString *displayMessage = message.length > 0 ? message : kLang(@"invalid_code_message");
    [PPAlertHelper showWarningIn:self
                           title:kLang(@"invalid_code_title")
                        subtitle:displayMessage];
}


#pragma mark - Firebase Verification

- (void)verifyPhoneCode:(NSString *)code on:(PPVerificationCodeViewController *)vc {
    if (self.isVerifyingCode || self.isRequestingResend) {
        PPVerificationLog(@"[Auth][OTP] Verification ignored | verifying=%d resend=%d", self.isVerifyingCode, self.isRequestingResend);
        return;
    }

    if (code.length != 6) {
        PPVerificationLog(@"[Auth][OTP] Verification rejected | codeLength=%lu", (unsigned long)code.length);
        return;
    }
    
    self.pendingAutomaticSubmissionCode = nil;
    self.isVerifyingCode = YES;
    NSString *rawVerificationID = self.verificationID;
    NSString *verificationID = [rawVerificationID isKindOfClass:[NSString class]]
        ? [rawVerificationID stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
        : @"";
    PPVerificationLog(@"[Auth][OTP] Verification starting | codeLength=%lu verificationIDLength=%lu currentUID=%@ customHandler=%d authHandler=%d",
                      (unsigned long)code.length,
                      (unsigned long)verificationID.length,
                      PPVerificationSafeUIDForLog([FIRAuth auth].currentUser),
                      (self.onCodeVerificationRequested != nil),
                      (self.onAuthResultSuccess != nil));

    if (self.onCodeVerificationRequested) {
        PPVerificationLog(@"[Auth][OTP] Invoking custom verification handler");
        [self setLoadingState:YES];
        __weak typeof(self) weakSelf = self;
        self.onCodeVerificationRequested(code, ^(BOOL success, NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) {
                    return;
                }

                [self setLoadingState:NO];
                self.isVerifyingCode = NO;

                if (!success) {
                    PPVerificationLog(@"[Auth][OTP] Custom verification failed | domain=%@ code=%ld", error.domain ?: @"", (long)error.code);
                    NSString *domain = [error.domain lowercaseString];
                    BOOL invalidCode =
                    (error.code == FIRAuthErrorCodeInvalidVerificationCode) ||
                    (error.code == FIRAuthErrorCodeSessionExpired) ||
                    [domain containsString:@"verification"];

                    if (invalidCode) {
                        [self showInvalidCodeError];
                    } else {
                        NSString *message = [self pp_localizedVerificationMessageForError:error
                                                                              fallbackKey:@"auth_error_message"];
                        [self showResendFailureAlertWithMessage:message];
                    }
                    return;
                }

                PPVerificationLog(@"[Auth][OTP] Custom verification succeeded");
                UINotificationFeedbackGenerator *gen = [[UINotificationFeedbackGenerator alloc] init];
                [gen notificationOccurred:UINotificationFeedbackTypeSuccess];
                [UIView animateWithDuration:0.25 animations:^{
                    self.cardView.alpha = 0.0;
                } completion:^(__unused BOOL finished) {
                    [self dismissViewControllerAnimated:YES completion:nil];
                }];
            });
        });
        return;
    }

    if (!verificationID || verificationID.length == 0) {
        PPVerificationLog(@"[Auth][OTP] Missing in-memory verification binding");
        self.isVerifyingCode = NO;
        [self showInvalidCodeErrorWithMessage:kLang(@"auth_session_expired_message") ?: kLang(@"auth_verification_start_failed")];
        return;
    }

    __weak typeof(self) weakSelf = self;
    @try {
        PPVerificationLog(@"[Auth][OTP] Creating Firebase credential | verificationIDLength=%lu codeLength=%lu",
                          (unsigned long)verificationID.length,
                          (unsigned long)code.length);
        FIRAuthCredential *credential =
            [[FIRPhoneAuthProvider provider] credentialWithVerificationID:verificationID
                                                        verificationCode:code];

        // Loading indicator in button
        [self setLoadingState:YES];

        PPVerificationLog(@"[Auth][OTP] Invoking Firebase credential sign-in");
        [[FIRAuth auth] signInWithCredential:credential
                                   completion:^(FIRAuthDataResult * _Nullable authResult,
                                                NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) {
                    PPVerificationLog(@"[Auth][OTP] Sign-in completion arrived after controller deallocation");
                    return;
                }

                // stop loading button
                [self setLoadingState:NO];
                self.isVerifyingCode = NO;

                if (error) {
                    PPVerificationLog(@"[Auth][OTP] Firebase sign-in failed | domain=%@ code=%ld currentUID=%@",
                                      error.domain ?: @"",
                                      (long)error.code,
                                      PPVerificationSafeUIDForLog([FIRAuth auth].currentUser));
                    NSString *message = [self pp_localizedVerificationMessageForError:error
                                                                          fallbackKey:@"invalid_code_message"];
                    [self showInvalidCodeErrorWithMessage:message];
                    return;
                }

                PPVerificationLog(@"[Auth][OTP] Firebase sign-in succeeded | resultUID=%@ currentUID=%@ isNewUser=%d",
                                  PPVerificationSafeUIDForLog(authResult.user),
                                  PPVerificationSafeUIDForLog([FIRAuth auth].currentUser),
                                  authResult.additionalUserInfo.isNewUser);
                [self handleSuccessfulAuth:authResult];
            });
        }];
    } @catch (NSException *exception) {
        PPVerificationLog(@"[Auth][OTP] Credential creation exception | name=%@", exception.name ?: @"");
        self.isVerifyingCode = NO;
        [self setLoadingState:NO];
        [self showInvalidCodeErrorWithMessage:kLang(@"auth_session_expired_message") ?: kLang(@"auth_verification_start_failed")];
    }
}

#pragma mark - Success Handling

- (void)handleSuccessfulAuth:(FIRAuthDataResult *)authResult {
    PPVerificationLog(@"[Auth][OTP] Success handling started | resultUID=%@ hasCallback=%d",
                      PPVerificationSafeUIDForLog(authResult.user),
                      (self.onAuthResultSuccess != nil));

    // Haptic
    UINotificationFeedbackGenerator *gen = [[UINotificationFeedbackGenerator alloc] init];
    [gen notificationOccurred:UINotificationFeedbackTypeSuccess];

    void (^successCallback)(FIRAuthDataResult *) = self.onAuthResultSuccess;
    PPVerificationLog(@"[Auth][OTP] Dismissing verification sheet | currentUID=%@ presenting=%@ presented=%@",
                      PPVerificationSafeUIDForLog([FIRAuth auth].currentUser),
                      NSStringFromClass(self.presentingViewController.class),
                      NSStringFromClass(self.presentedViewController.class));

    [UIView animateWithDuration:0.25 animations:^{
        self.cardView.alpha = 0.0;
    } completion:^(BOOL finished) {
        PPVerificationLog(@"[Auth][OTP] Verification UI completed");
        if (successCallback) {
            successCallback(authResult);
        }
    }];
}


- (void)setLoadingState:(BOOL)loading {
    self.continueButton.enabled = !loading && !self.isRequestingResend && (self.codeField.text.length == 6);
    self.codeField.enabled = !loading && !self.isRequestingResend;
    [PPAuthScaffoldView styleOnboardingAction:self.continueButton title:kLang(@"auth_onboard_verify") enabled:self.continueButton.enabled loading:loading];

    self.changeNumberButton.enabled = !loading;
    self.navigationBackButton.enabled = !loading;
    self.navigationItem.leftBarButtonItem.enabled = !loading;
    self.navigationItem.leftBarButtonItem.customView.userInteractionEnabled = !loading;
    self.resendButton.enabled = !loading && !self.isRequestingResend && self.remainingSeconds <= 0;
}

- (void)animateVerificationEntranceIfNeeded {
    if (self.didAnimateEntrance) {
        return;
    }
    self.didAnimateEntrance = YES;

    [PPAuthScaffoldView animateEntranceForViews:@[
        self.cardView
    ] inContainer:self.view];
}

@end
