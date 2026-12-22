//
//  PPUserSigningController.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 17/11/2025.
//


#import "PPUserSigningController.h"
#import "CitiesManager.h"
#import "CountryModel.h"
#import "PPRootTabBarController.h"
#import "PPAuthScaffoldView.h"
@import FirebaseAuth;

static NSString * const kPPUsersCollection = @"UsersCol";
static NSString * const kPPFirestoreUserNameField = @"UserName";
static NSString * const kPPSheetCustomMediumDetentIdentifier = @"pp_auth_custom_medium";
static NSUInteger const kPPMinimumPhoneDigits = 6;
static NSUInteger const kPPMaxE164TotalDigits = 15;
static NSTimeInterval const kPPSMSCooldownSeconds = 30.0;
static NSTimeInterval const kPPPhoneVerificationStartTimeoutSeconds = 30.0;
static NSInteger const kPPAppleSignInMaxRetryCount = 1;
static NSInteger const kPPGoogleSignInConfigMissingCode = 1010;
static NSString * const kPPGoogleSignInClientIDKey = @"GIDClientID";
static NSString * const kPPGoogleSignInServerClientIDKey = @"GIDServerClientID";
static NSString * const kPPGoogleClientIDSuffix = @".apps.googleusercontent.com";
static NSString * const kPPGoogleReversedClientIDPrefix = @"com.googleusercontent.apps.";
static NSString * const kPPHomeNearbySelectedAreaNameDefaultsKey = @"pp.home.nearby.areaName";
static NSString * const kPPAuthLastPhoneCountryDialCodeDefaultsKey = @"pp.auth.lastPhoneCountryDialCode";

static void PPResolvePhoneBoundsForDialDigits(NSString *dialDigits, NSUInteger *minOut, NSUInteger *maxOut) {
    static NSDictionary<NSString *, NSArray<NSNumber *> *> *boundsByDial = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        boundsByDial = @{
            @"974": @[@8, @8],   // Qatar
            @"973": @[@8, @8],   // Bahrain
            @"965": @[@8, @8],   // Kuwait
            @"968": @[@8, @8],   // Oman
            @"966": @[@9, @9],   // Saudi Arabia
            @"971": @[@8, @9],   // UAE
            @"962": @[@8, @9],   // Jordan
            @"970": @[@8, @9],   // Palestine
            @"963": @[@8, @9],   // Syria
            @"961": @[@7, @8],   // Lebanon
            @"967": @[@7, @9],   // Yemen
            @"20":  @[@9, @10],  // Egypt
            @"964": @[@9, @10]   // Iraq
        };
    });

    NSArray<NSNumber *> *bounds = dialDigits.length > 0 ? boundsByDial[dialDigits] : nil;
    NSUInteger minLen = bounds ? bounds[0].unsignedIntegerValue : kPPMinimumPhoneDigits;
    NSUInteger maxLen = bounds ? bounds[1].unsignedIntegerValue : (kPPMaxE164TotalDigits > dialDigits.length ? (kPPMaxE164TotalDigits - dialDigits.length) : 12);
    maxLen = MIN(maxLen, (kPPMaxE164TotalDigits > dialDigits.length ? (kPPMaxE164TotalDigits - dialDigits.length) : maxLen));
    if (minOut) *minOut = minLen;
    if (maxOut) *maxOut = MAX(minLen, maxLen);
}

static UIFont *PPAuthScaledFont(UIFont *font, UIFontTextStyle textStyle) {
    if (!font) {
        return [UIFont preferredFontForTextStyle:textStyle];
    }
    if (font.fontDescriptor.fontAttributes[UIFontDescriptorTextStyleAttribute] != nil) {
        return font;
    }
    return [[UIFontMetrics metricsForTextStyle:textStyle] scaledFontForFont:font];
}

#if DEBUG
#define PPAuthDebugLog(...) NSLog(__VA_ARGS__)
#else
#define PPAuthDebugLog(...)
#endif

static inline void PPDispatchMain(void (^block)(void)) {
    if (!block) {
        return;
    }
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

@interface PPUserSigningController () <ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding, UITextFieldDelegate>

#pragma mark - UI Components
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIView *onboardingTopBar;
@property (nonatomic, strong) UIStackView *containerStack;
@property (nonatomic, strong) UIStackView *headerStack;
@property (nonatomic, strong) NSLayoutConstraint *artHeight;
@property (nonatomic, strong) UIView *phoneSectionCard;
@property (nonatomic, strong) UIView *socialSectionCard;
@property (nonatomic, strong) UILabel *phoneLiveLabel;
@property (nonatomic, strong) UIButton *otherMethodsButton;

// Phone Auth
@property (nonatomic, strong) UIStackView *phoneStack;
@property (nonatomic, strong) UIButton *countryCodePickerBtn;
@property (nonatomic, strong) UITextField *phoneNumberField;
@property (nonatomic, strong) UIButton *continuePhoneButton;

// Social Auth
@property (nonatomic, strong) UIView *separatorView;
@property (nonatomic, strong) UIButton *appleSignInButton;
@property (nonatomic, strong) UIButton *googleSignInButton;
@property (nonatomic, strong) UIButton *closeButton;

#pragma mark - State
@property (nonatomic, strong) NSString *verificationID;
@property (nonatomic, strong) NSString *currentNonce;
@property (nonatomic, strong) NSString *currentPhoneCode;
@property (nonatomic, strong, nullable) CountryCodeModel *autoDetectedCountry;
@property (nonatomic, copy, nullable) NSArray<CountryCodeModel *> *cachedCountriesByDialLength;
@property (nonatomic, strong) NSString *normalizedPhoneDigits;
@property (nonatomic, assign) BOOL phoneInputIsTooLong;
@property (nonatomic, assign) BOOL phoneInputHasInvalidCharacters;
@property (nonatomic, assign) BOOL isKeyboardVisible;
@property (nonatomic, assign) BOOL keyboardObserversRegistered;
@property (nonatomic, assign) BOOL isAuthenticating;
@property (nonatomic, assign) BOOL isRequestingPhoneVerification;
@property (nonatomic, assign) NSUInteger phoneVerificationRequestToken;
@property (nonatomic, assign) NSInteger appleSignInRetryCount;
@property (nonatomic, assign) NSInteger phoneCooldownRemaining;
@property (nonatomic, strong, nullable) NSTimer *phoneCooldownTimer;
@property (nonatomic, strong, nullable) NSArray *savedSheetDetents;
@property (nonatomic, assign) BOOL didAnimateEntrance;
@end

@implementation PPUserSigningController

#pragma mark - Initialization

- (instancetype)initWithPresentationStyle:(PPUserSigningPresentationStyle)style {
    self = [super init];
    if (self) {
        _presentationStyle = style;
        _defaultCountryCode = @"+974";
        _shouldAutoDismissOnSuccess = YES;
        _shouldCreateUserDocument = YES;
    }
    return self;
}

- (instancetype)init {
    return [self initWithPresentationStyle:PPUserSigningPresentationStyleSheet];
}

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.edgesForExtendedLayout = UIRectEdgeAll;
    self.extendedLayoutIncludesOpaqueBars = YES;
    self.navigationItem.hidesBackButton = YES;
    [self setupView];
    [self setupConstraints];
}

- (void)dealloc {
    [self.phoneCooldownTimer invalidate];
    self.phoneCooldownTimer = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Setup

- (void)setupView {
    [self configureModalPresentation];
    [self createUI];
    [self pp_configureNavigationChrome];
}

- (void)configureModalPresentation {
    self.modalPresentationStyle = UIModalPresentationFullScreen;
    self.modalInPresentation  = NO;
}

- (void)createUI {
    // Scroll View
    self.scrollView = [[UIScrollView alloc] init];
    self.scrollView.showsVerticalScrollIndicator = NO;
    self.scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.scrollEnabled = YES;
    self.scrollView.alwaysBounceVertical = NO;
    self.scrollView.backgroundColor = UIColor.clearColor;
    self.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:self.scrollView];
    
    // Container Stack
    self.containerStack = [[UIStackView alloc] init];
    self.containerStack.axis = UILayoutConstraintAxisVertical;
    self.containerStack.spacing = 18;
    self.containerStack.alignment = UIStackViewAlignmentFill;
    self.containerStack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scrollView addSubview:self.containerStack];
    
    [self setupHeader];

    // Phone Auth Section
    [self setupPhoneAuthSection];
    
    // Separator
    [self setupSeparator];
    
    // Social Auth Section
    [self setupSocialAuthSection];
    
    self.otherMethodsButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.otherMethodsButton setTitle:kLang(@"auth_onboard_methods") forState:UIControlStateNormal];
    [PPAuthScaffoldView styleOnboardingLink:self.otherMethodsButton];
    [self.otherMethodsButton addTarget:self action:@selector(pp_showSignInMethods) forControlEvents:UIControlEventTouchUpInside];
    self.otherMethodsButton.hidden = YES;
    [self.containerStack addArrangedSubview:self.otherMethodsButton];
}

- (void)setupHeader {
    UIImageView *art = [PPAuthScaffoldView onboardingArtwork:@"PPAuthPaperWelcome"];
    UILabel *title = [PPAuthScaffoldView onboardingLabel:kLang(@"auth_onboard_reference_welcome") size:34 bold:YES];
    UILabel *subtitle = [PPAuthScaffoldView onboardingLabel:kLang(@"auth_onboard_edit_anytime") size:17 bold:NO];
    self.headerStack = [[UIStackView alloc] initWithArrangedSubviews:@[art, title, subtitle]];
    self.headerStack.axis = UILayoutConstraintAxisVertical;
    self.headerStack.spacing = PPSpaceXS;
    [self.headerStack setCustomSpacing:PPSpaceXL afterView:art];
    self.artHeight = [art.heightAnchor constraintEqualToConstant:175];
    self.artHeight.priority = 999;
    self.artHeight.active = YES;
    [self.containerStack addArrangedSubview:self.headerStack];
    [self.containerStack setCustomSpacing:PPSpaceXL afterView:self.headerStack];
}

- (void)pp_configureNavigationChrome {
    [PPAuthScaffoldView configureOnboardingNavigation:self step:1];
    if (self.presentationStyle == PPUserSigningPresentationStyleSheet && !self.closeButton) {
        self.closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [self.closeButton setTitle:kLang(@"auth_onboard_later") forState:UIControlStateNormal];
        self.closeButton.accessibilityIdentifier = @"pp.auth.navigation.maybeLater";
        [self.closeButton addTarget:self action:@selector(handleClose) forControlEvents:UIControlEventTouchUpInside];
        [PPAuthScaffoldView styleOnboardingLink:self.closeButton];
    }
    if (self.navigationController) {
        if (self.closeButton) {
            self.navigationItem.leftBarButtonItem = [PPAuthScaffoldView standaloneNavigationItemWithButton:self.closeButton];
        }
    } else if (!self.onboardingTopBar) {
        UIView *bar = [UIView new];
        bar.translatesAutoresizingMaskIntoConstraints = NO;
        bar.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
        UIView *progress = [PPAuthScaffoldView onboardingProgressForStep:1];
        progress.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:bar];
        [bar addSubview:progress];
        [NSLayoutConstraint activateConstraints:@[
            [bar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
            [bar.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
            [bar.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
            [bar.heightAnchor constraintEqualToConstant:44],
            [progress.centerXAnchor constraintEqualToAnchor:bar.centerXAnchor],
            [progress.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor]
        ]];
        if (self.closeButton) {
            [bar addSubview:self.closeButton];
            [NSLayoutConstraint activateConstraints:@[
                [self.closeButton.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:PPSpaceXL],
                [self.closeButton.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
                [self.closeButton.trailingAnchor constraintLessThanOrEqualToAnchor:progress.leadingAnchor constant:-PPSpaceSM]
            ]];
        }
        self.onboardingTopBar = bar;
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self pp_configureNavigationChrome];
    [self pp_updateEntryLayout];
    [self pp_applyCountryCodeToButton:self.currentPhoneCode];
    if (!self.keyboardObserversRegistered) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(keyboardWillShow:)
                                                     name:UIKeyboardWillShowNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(keyboardWillHide:)
                                                     name:UIKeyboardWillHideNotification
                                                   object:nil];
        self.keyboardObserversRegistered = YES;
    }
    [self updateContinuePhoneButtonState];
    [self pp_animateEntranceIfNeeded];
    
}



-(void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    if (self.isRequestingPhoneVerification) {
        self.phoneVerificationRequestToken += 1;
        self.isRequestingPhoneVerification = NO;
        self.isAuthenticating = NO;
        [self setInteractionEnabled:YES];
        [self updateContinuePhoneButtonState];
    }
    [PPHUD dismiss];
    if (self.keyboardObserversRegistered) {
        [[NSNotificationCenter defaultCenter] removeObserver:self name:UIKeyboardWillShowNotification object:nil];
        [[NSNotificationCenter defaultCenter] removeObserver:self name:UIKeyboardWillHideNotification object:nil];
        self.keyboardObserversRegistered = NO;
    }
    self.isKeyboardVisible = NO;
    [self unlockSheetDetentAfterKeyboard];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    [self pp_updateEntryLayout];
}

- (void)pp_updateEntryLayout {
    CGFloat height = CGRectGetHeight(self.view.bounds);
    CGFloat artHeight = height < 720 ? 110 : MIN(175, height * 0.205);
    if (self.artHeight.constant != artHeight) self.artHeight.constant = artHeight;

    BOOL focused = self.isKeyboardVisible && self.phoneNumberField.isFirstResponder;
    BOOL compact = focused && (height < 750 || UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory));
    // Removing a section from the stack preserves its internal tap targets and
    // avoids fighting the zero-height constraint UIKit gives hidden stacks.
    if (focused && self.headerStack.superview) {
        [self.headerStack removeFromSuperview];
    } else if (!focused && !self.headerStack.superview) {
        [self.containerStack insertArrangedSubview:self.headerStack atIndex:0];
        [self.containerStack setCustomSpacing:PPSpaceXL afterView:self.headerStack];
    }
    if (compact && self.socialSectionCard.superview) {
        [self.separatorView removeFromSuperview];
        [self.socialSectionCard removeFromSuperview];
        self.otherMethodsButton.hidden = NO;
    } else if (!compact && !self.socialSectionCard.superview) {
        self.otherMethodsButton.hidden = YES;
        [self.containerStack addArrangedSubview:self.separatorView];
        [self.containerStack addArrangedSubview:self.socialSectionCard];
    }
}

- (void)pp_showSignInMethods {
    [self.view endEditing:YES];
    [self.scrollView setContentOffset:CGPointZero animated:!UIAccessibilityIsReduceMotionEnabled()];
}

- (void)showPickerSheetWithData:(NSMutableArray *)data {
    
    __weak typeof(self) w = self;
    PPSelectOptionViewController *vc = [[PPSelectOptionViewController alloc] initWithOptions:data title:@"" row:nil presentationStyle:PPSelectOptionPresentationSheet completion:^(id  _Nullable selectedObject) {
        PPDispatchMain(^{
            if (!w || ![selectedObject isKindOfClass:[CountryCodeModel class]]) {
                return;
            }
            CountryCodeModel *selectedCountry = (CountryCodeModel *)selectedObject;
            NSString *safePhoneCode = selectedCountry.phoneCode.length
            ? [w normalizedCountryCode:selectedCountry.phoneCode]
            : (w.currentPhoneCode.length ? w.currentPhoneCode : w.defaultCountryCode);
            if (safePhoneCode.length == 0) {
                return;
            }
            w.autoDetectedCountry = selectedCountry;
            w.currentPhoneCode = safePhoneCode;
            [[NSUserDefaults standardUserDefaults] setObject:safePhoneCode
                                                      forKey:kPPAuthLastPhoneCountryDialCodeDefaultsKey];
            [w pp_applyCountryCodeToButton:safePhoneCode];
            [w.countryCodePickerBtn setNeedsLayout];
            [w.countryCodePickerBtn layoutIfNeeded];
            [w handlePhoneFieldChanged:w.phoneNumberField];
        });
        
    }];
    vc.optionCellBackgroundColor = UIColor.secondarySystemBackgroundColor;
    [self presentViewController:vc animated:YES completion:nil];
    
}



- (void)showCountries
{
    NSArray<CountryCodeModel *> *countries = [self pp_countriesForSelection];
    if (countries.count == 0) {
        return;
    }
    [self showPickerSheetWithData:[countries mutableCopy]];
}

- (void)setupPhoneAuthSection {
    NSArray<CountryCodeModel *> *countries = [self pp_countriesForSelection];
    self.autoDetectedCountry = [self pp_resolveAutomaticCountryFromCountries:countries];
    NSString *resolvedPhoneCode = self.autoDetectedCountry.phoneCode.length
    ? self.autoDetectedCountry.phoneCode
    : [self normalizedCountryCode:self.defaultCountryCode];
    self.currentPhoneCode = [self normalizedCountryCode:resolvedPhoneCode];

    self.countryCodePickerBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.countryCodePickerBtn.configuration = [UIButtonConfiguration plainButtonConfiguration];
    self.countryCodePickerBtn.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    self.countryCodePickerBtn.accessibilityIdentifier = @"pp.auth.countryPicker";
    [self.countryCodePickerBtn addTarget:self action:@selector(showCountries) forControlEvents:UIControlEventTouchUpInside];
    [self.countryCodePickerBtn.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG].active = YES;
    [self.countryCodePickerBtn setContentHuggingPriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];
    [self.countryCodePickerBtn setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];

    self.phoneNumberField = [self createPhoneTextField];
    self.phoneNumberField.placeholder = kLang(@"auth_onboard_phone");
    self.phoneNumberField.keyboardType = UIKeyboardTypeASCIICapableNumberPad;
    self.phoneNumberField.textContentType = UITextContentTypeTelephoneNumber;
    self.phoneNumberField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.phoneNumberField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.phoneNumberField.returnKeyType = UIReturnKeyDone;
    self.phoneNumberField.delegate = self;
    self.phoneNumberField.accessibilityLabel = kLang(@"mobileNoField");
    self.phoneNumberField.accessibilityIdentifier = @"pp.auth.phoneField";
    [self.phoneNumberField addTarget:self action:@selector(handlePhoneFieldChanged:) forControlEvents:UIControlEventEditingChanged];
    // Keep international number entry physical order stable across languages.
    UIView *divider = [UIView new];
    divider.backgroundColor = UIColor.separatorColor;
    [divider.widthAnchor constraintEqualToConstant:1.0].active = YES;
    [divider.heightAnchor constraintEqualToConstant:26.0].active = YES;
    self.phoneStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.countryCodePickerBtn, divider, self.phoneNumberField]];
    self.phoneStack.axis = UILayoutConstraintAxisHorizontal;
    self.phoneStack.alignment = UIStackViewAlignmentCenter;
    self.phoneStack.layoutMarginsRelativeArrangement = YES;
    self.phoneStack.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 0, 0, PPSpaceSM);
    self.phoneStack.layer.cornerRadius = PPCorner16;
    self.phoneStack.layer.cornerCurve = kCACornerCurveContinuous;
    self.phoneStack.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    [self.phoneStack.heightAnchor constraintGreaterThanOrEqualToConstant:59.0].active = YES;
    [self.phoneNumberField setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    NSLayoutConstraint *usableWidth = [self.phoneNumberField.widthAnchor constraintGreaterThanOrEqualToConstant:100];
    usableWidth.priority = 999;
    usableWidth.active = YES;

    self.continuePhoneButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.continuePhoneButton.accessibilityIdentifier = @"pp.auth.sendCode";
    [self.continuePhoneButton.heightAnchor constraintGreaterThanOrEqualToConstant:54.0].active = YES;
    [self.continuePhoneButton addTarget:self action:@selector(handlePhoneSignIn) forControlEvents:UIControlEventTouchUpInside];
    [PPAuthScaffoldView addPressMotionToControl:self.continuePhoneButton];

    UILabel *phoneSectionTitleLabel = [PPAuthScaffoldView onboardingLabel:kLang(@"auth_step_mobile_number") size:17 bold:YES];
    self.phoneLiveLabel = [[UILabel alloc] init];
    self.phoneLiveLabel.font = PPAuthScaledFont([GM MidFontWithSize:13.5] ?: [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium], UIFontTextStyleFootnote);
    self.phoneLiveLabel.adjustsFontForContentSizeCategory = YES;
    self.phoneLiveLabel.textColor = UIColor.secondaryLabelColor;
    self.phoneLiveLabel.numberOfLines = 0;
    self.phoneLiveLabel.textAlignment = [Language alignmentForCurrentLanguage];

    UIStackView *phoneSectionStack = [[UIStackView alloc] initWithArrangedSubviews:@[phoneSectionTitleLabel, self.phoneStack, self.phoneLiveLabel, self.continuePhoneButton]];
    phoneSectionStack.axis = UILayoutConstraintAxisVertical;
    phoneSectionStack.spacing = PPSpaceMD;
    [phoneSectionStack setCustomSpacing:PPSpaceSM afterView:phoneSectionTitleLabel];
    [phoneSectionStack setCustomSpacing:18.0 afterView:self.phoneStack];
    [phoneSectionStack setCustomSpacing:18.0 afterView:self.phoneLiveLabel];
    phoneSectionStack.translatesAutoresizingMaskIntoConstraints = NO;

    self.phoneSectionCard = [[UIView alloc] initWithFrame:CGRectZero];
    self.phoneSectionCard.translatesAutoresizingMaskIntoConstraints = NO;
    self.phoneSectionCard.backgroundColor = UIColor.clearColor;
    [self.phoneSectionCard addSubview:phoneSectionStack];
    [self.containerStack addArrangedSubview:self.phoneSectionCard];

    [NSLayoutConstraint activateConstraints:@[
        [phoneSectionStack.topAnchor constraintEqualToAnchor:self.phoneSectionCard.topAnchor],
        [phoneSectionStack.leadingAnchor constraintEqualToAnchor:self.phoneSectionCard.leadingAnchor],
        [phoneSectionStack.trailingAnchor constraintEqualToAnchor:self.phoneSectionCard.trailingAnchor],
        [phoneSectionStack.bottomAnchor constraintEqualToAnchor:self.phoneSectionCard.bottomAnchor]
    ]];

    [self refreshPhoneLiveState];
    
}


- (void)setupSeparator {
    UIView *separatorContainer = [[UIView alloc] init];
    separatorContainer.translatesAutoresizingMaskIntoConstraints = NO;

    UIView *leadingLine = [[UIView alloc] init];
    leadingLine.translatesAutoresizingMaskIntoConstraints = NO;
    leadingLine.backgroundColor = UIColor.ppSurfaceBorder;

    UIView *trailingLine = [[UIView alloc] init];
    trailingLine.translatesAutoresizingMaskIntoConstraints = NO;
    trailingLine.backgroundColor = UIColor.ppSurfaceBorder;

    UILabel *separatorLabel = [[UILabel alloc] init];
    separatorLabel.translatesAutoresizingMaskIntoConstraints = NO;
    separatorLabel.text = kLang(@"auth_onboard_or");
    separatorLabel.font = PPAuthScaledFont([GM MidFontWithSize:15], UIFontTextStyleFootnote);
    separatorLabel.adjustsFontForContentSizeCategory = YES;
    separatorLabel.textColor = UIColor.secondaryLabelColor;
    separatorLabel.textAlignment = NSTextAlignmentCenter;

    [separatorContainer addSubview:leadingLine];
    [separatorContainer addSubview:separatorLabel];
    [separatorContainer addSubview:trailingLine];
    [separatorContainer.heightAnchor constraintGreaterThanOrEqualToAnchor:separatorLabel.heightAnchor].active = YES;

    [NSLayoutConstraint activateConstraints:@[
        [separatorLabel.centerXAnchor constraintEqualToAnchor:separatorContainer.centerXAnchor],
        [separatorLabel.centerYAnchor constraintEqualToAnchor:separatorContainer.centerYAnchor],
        [leadingLine.leadingAnchor constraintEqualToAnchor:separatorContainer.leadingAnchor],
        [leadingLine.trailingAnchor constraintEqualToAnchor:separatorLabel.leadingAnchor constant:-12],
        [leadingLine.centerYAnchor constraintEqualToAnchor:separatorContainer.centerYAnchor],
        [leadingLine.heightAnchor constraintEqualToConstant:1],
        [trailingLine.leadingAnchor constraintEqualToAnchor:separatorLabel.trailingAnchor constant:12],
        [trailingLine.trailingAnchor constraintEqualToAnchor:separatorContainer.trailingAnchor],
        [trailingLine.centerYAnchor constraintEqualToAnchor:separatorContainer.centerYAnchor],
        [trailingLine.heightAnchor constraintEqualToConstant:1]
    ]];

    self.separatorView = separatorContainer;
    [self.containerStack addArrangedSubview:self.separatorView];
}

- (void)setupSocialAuthSection {
    UIStackView *socialStack = [[UIStackView alloc] init];
    socialStack.axis = UILayoutConstraintAxisVertical;
    socialStack.spacing = 12;
    
    // Apple Sign In
    if (@available(iOS 13.0, *)) {
        self.appleSignInButton = [self createSocialButtonWithTitle:kLang(@"login_with_apple")
                                                          iconName:@"applelogo"
                                                         isPrimary:YES];
        [self.appleSignInButton addTarget:self action:@selector(handleAppleSignIn) forControlEvents:UIControlEventTouchUpInside];
        [socialStack addArrangedSubview:self.appleSignInButton];
    }
    
    // Google Sign In
    self.googleSignInButton = [self createSocialButtonWithTitle:kLang(@"login_with_google")
                                                       iconName:@"google2"
                                                      isPrimary:NO];
    [self.googleSignInButton addTarget:self action:@selector(handleGoogleSignIn) forControlEvents:UIControlEventTouchUpInside];
    [socialStack addArrangedSubview:self.googleSignInButton];
    
    UIStackView *socialSectionStack = [[UIStackView alloc] initWithArrangedSubviews:@[socialStack]];
    socialSectionStack.axis = UILayoutConstraintAxisVertical;
    socialSectionStack.spacing = 12.0;
    socialSectionStack.translatesAutoresizingMaskIntoConstraints = NO;

    self.socialSectionCard = [[UIView alloc] initWithFrame:CGRectZero];
    self.socialSectionCard.translatesAutoresizingMaskIntoConstraints = NO;
    self.socialSectionCard.backgroundColor = UIColor.clearColor;
    [self.socialSectionCard addSubview:socialSectionStack];
    [self.containerStack addArrangedSubview:self.socialSectionCard];

    [NSLayoutConstraint activateConstraints:@[
        [socialSectionStack.topAnchor constraintEqualToAnchor:self.socialSectionCard.topAnchor constant:0],
        [socialSectionStack.leadingAnchor constraintEqualToAnchor:self.socialSectionCard.leadingAnchor constant:0],
        [socialSectionStack.trailingAnchor constraintEqualToAnchor:self.socialSectionCard.trailingAnchor constant:0],
        [socialSectionStack.bottomAnchor constraintEqualToAnchor:self.socialSectionCard.bottomAnchor constant:0]
    ]];
}


#pragma mark - UI Factory Methods

- (UITextField *)createPhoneTextField {
    UITextField *textField = [[UITextField alloc] init];
    textField.translatesAutoresizingMaskIntoConstraints = NO;
    textField.font = PPAuthScaledFont([GM boldFontWithSize:18.0] ?: [UIFont systemFontOfSize:18.0 weight:UIFontWeightSemibold], UIFontTextStyleHeadline);
    textField.adjustsFontForContentSizeCategory = YES;
    textField.textColor = [UIColor labelColor];
    textField.backgroundColor = UIColor.clearColor;
    textField.keyboardType = UIKeyboardTypeASCIICapableNumberPad;
    textField.textAlignment = NSTextAlignmentLeft;
    textField.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    textField.tintColor = [PPAuthScaffoldView onboardingTint];
    UIView *paddingView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 16, 20)];
    textField.leftView = paddingView;
    textField.leftViewMode = UITextFieldViewModeAlways;
    [textField.heightAnchor constraintGreaterThanOrEqualToConstant:56.0].active = YES;
    
    return textField;
}


- (UIButton *)createSocialButtonWithTitle:(NSString *)title iconName:(NSString *)iconName isPrimary:(BOOL)isPrimary {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    
    UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
    UIImage *iconImage = isPrimary ? nil : [UIImage imageNamed:iconName];
    if (iconImage) {
        CGFloat maxDimension = 20.0;
        if (MAX(iconImage.size.width, iconImage.size.height) > maxDimension) {
            CGFloat aspectRatio = iconImage.size.width / MAX(iconImage.size.height, 1.0);
            CGSize targetSize = aspectRatio >= 1.0
            ? CGSizeMake(maxDimension, maxDimension / MAX(aspectRatio, 1.0))
            : CGSizeMake(maxDimension * aspectRatio, maxDimension);
            UIGraphicsBeginImageContextWithOptions(targetSize, NO, 0.0);
            [iconImage drawInRect:(CGRect){CGPointZero, targetSize}];
            UIImage *resizedImage = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
            if (resizedImage) {
                iconImage = resizedImage;
            }
        }
        iconImage = [iconImage imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    } else {
        UIImageSymbolConfiguration *symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold];
        iconImage = [[UIImage systemImageNamed:iconName] imageByApplyingSymbolConfiguration:symbolConfig];
    }
    config.image = iconImage;
    config.imagePlacement = NSDirectionalRectEdgeLeading;
    config.imagePadding = 12;
    config.title = title;
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    config.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    config.baseForegroundColor = isPrimary ? UIColor.systemBackgroundColor : UIColor.ppTextPrimary;
    config.baseBackgroundColor = isPrimary ? UIColor.labelColor : UIColor.secondarySystemGroupedBackgroundColor;
    config.background.backgroundColor = config.baseBackgroundColor;
    config.background.cornerRadius = 14;
    config.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    config.background.strokeColor = isPrimary ? UIColor.clearColor : UIColor.separatorColor;
    config.background.strokeWidth = isPrimary ? 0.0 : 1.0;
    config.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceBase, PPSpaceMD, PPSpaceBase);
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey,id> * _Nonnull(NSDictionary<NSAttributedStringKey,id> * _Nonnull incoming) {
        NSMutableDictionary *attrs = incoming.mutableCopy ?: [NSMutableDictionary dictionary];
        attrs[NSFontAttributeName] = [PPAuthScaffoldView titleFontWithSize:17 textStyle:UIFontTextStyleHeadline];
        return attrs;
    };
    
   
    button.configuration = config;
    button.layer.cornerRadius = 14.0;
    button.layer.masksToBounds = NO;
    [PPAuthScaffoldView addPressMotionToControl:button];
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG].active = YES;
    
    return button;
}

#pragma mark - Constraints

- (void)setupConstraints {
    UILayoutGuide *contentGuide = self.scrollView.contentLayoutGuide;
    UILayoutGuide *frameGuide = self.scrollView.frameLayoutGuide;
    NSLayoutConstraint *preferred = [self.containerStack.widthAnchor constraintEqualToAnchor:frameGuide.widthAnchor constant:-2 * PPSpaceXL];
    preferred.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        [self.scrollView.topAnchor constraintEqualToAnchor:(self.onboardingTopBar ? self.onboardingTopBar.bottomAnchor : self.view.safeAreaLayoutGuide.topAnchor)],
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor],
        [self.containerStack.topAnchor constraintEqualToAnchor:contentGuide.topAnchor constant:PPSpaceMD],
        [self.containerStack.bottomAnchor constraintEqualToAnchor:contentGuide.bottomAnchor constant:-PPSpaceXL],
        [self.containerStack.centerXAnchor constraintEqualToAnchor:frameGuide.centerXAnchor],
        [contentGuide.widthAnchor constraintEqualToAnchor:frameGuide.widthAnchor],
        [self.containerStack.widthAnchor constraintLessThanOrEqualToConstant:480.0],
        preferred
    ]];
}

#pragma mark - Keyboard Handling

- (void)keyboardWillShow:(NSNotification *)notification {
    if (self.isKeyboardVisible || !self.phoneNumberField.isFirstResponder) return;
    self.isKeyboardVisible = YES;
    [self pp_updateEntryLayout];
    [self.scrollView setContentOffset:CGPointZero animated:NO];
    [self lockSheetDetentForKeyboard];
}

- (void)keyboardWillHide:(NSNotification *)notification {
    if (!self.isKeyboardVisible) return;
    self.isKeyboardVisible = NO;
    [self pp_updateEntryLayout];
    [self unlockSheetDetentAfterKeyboard];
}

- (void)lockSheetDetentForKeyboard {
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = self.sheetPresentationController;
        if (!sheet) {
            return;
        }
        self.savedSheetDetents = sheet.detents;
        sheet.prefersScrollingExpandsWhenScrolledToEdge = NO;
        if (@available(iOS 16.0, *)) {
            [sheet animateChanges:^{
                sheet.selectedDetentIdentifier = kPPSheetCustomMediumDetentIdentifier;
            }];
        } else {
            sheet.largestUndimmedDetentIdentifier = UISheetPresentationControllerDetentIdentifierMedium;
        }
    }
}

- (void)unlockSheetDetentAfterKeyboard {
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = self.sheetPresentationController;
        if (!sheet) {
            return;
        }
        if (self.savedSheetDetents.count > 0) {
            sheet.detents = self.savedSheetDetents;
            self.savedSheetDetents = nil;
        }
        sheet.prefersScrollingExpandsWhenScrolledToEdge = YES;
        if (@available(iOS 16.0, *)) {
            [sheet animateChanges:^{
                sheet.selectedDetentIdentifier = kPPSheetCustomMediumDetentIdentifier;
            }];
        } else {
            sheet.largestUndimmedDetentIdentifier = nil;
        }
    }
}
  

#pragma mark - Auth Handlers

- (NSString *)normalizedCountryCode:(NSString *)countryCode {
    NSString *trimmed = [[countryCode ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] stringByReplacingOccurrencesOfString:@" " withString:@""];
    if (trimmed.length == 0) {
        return self.defaultCountryCode ?: @"+974";
    }
    if (![trimmed hasPrefix:@"+"]) {
        trimmed = [@"+" stringByAppendingString:trimmed];
    }
    return trimmed;
}

- (CountryCodeModel *)pp_countryWithID:(NSInteger)countryID
                           inCountries:(NSArray<CountryCodeModel *> *)countries {
    if (countryID <= 0 || countries.count == 0) {
        return nil;
    }
    for (CountryCodeModel *country in countries) {
        if (country.ID == countryID) {
            return country;
        }
    }
    return nil;
}

- (CountryCodeModel *)pp_countryWithISOCode:(NSString *)isoCode
                                 inCountries:(NSArray<CountryCodeModel *> *)countries {
    if (isoCode.length == 0 || countries.count == 0) {
        return nil;
    }
    NSString *normalizedISO = isoCode.uppercaseString;
    for (CountryCodeModel *country in countries) {
        if ([country.isoCountryCode.uppercaseString isEqualToString:normalizedISO]) {
            return country;
        }
    }
    return nil;
}

- (CountryCodeModel *)pp_countryWithPhoneCode:(NSString *)phoneCode
                                   inCountries:(NSArray<CountryCodeModel *> *)countries {
    NSString *normalizedCode = [self normalizedCountryCode:phoneCode];
    if (normalizedCode.length == 0 || countries.count == 0) {
        return nil;
    }
    for (CountryCodeModel *country in countries) {
        if ([[self normalizedCountryCode:country.phoneCode] isEqualToString:normalizedCode]) {
            return country;
        }
    }
    return nil;
}

- (CountryCodeModel *)pp_countryFromE164MobileNumber:(NSString *)mobileNumber
                                             inCountries:(NSArray<CountryCodeModel *> *)countries {
    NSString *number = [[PPSafeString(mobileNumber)
                         stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] copy];
    if (![number hasPrefix:@"+"] || countries.count == 0) {
        return nil;
    }

    CountryCodeModel *matchedCountry = nil;
    NSUInteger matchedDialLength = 0;
    for (CountryCodeModel *country in countries) {
        NSString *dialCode = [self normalizedCountryCode:country.phoneCode];
        if (dialCode.length > matchedDialLength && [number hasPrefix:dialCode]) {
            matchedCountry = country;
            matchedDialLength = dialCode.length;
        }
    }
    return matchedCountry;
}

- (void)pp_persistPhoneCountryFromMobileNumber:(NSString *)mobileNumber {
    NSArray<CountryCodeModel *> *countries = [self pp_countriesForSelection];
    CountryCodeModel *phoneCountry = [self pp_countryFromE164MobileNumber:mobileNumber
                                                               inCountries:countries];
    NSString *dialCode = [self normalizedCountryCode:phoneCountry.phoneCode];
    if (dialCode.length > 0) {
        [[NSUserDefaults standardUserDefaults] setObject:dialCode
                                                  forKey:kPPAuthLastPhoneCountryDialCodeDefaultsKey];
    }
}

- (CountryCodeModel *)pp_countryForAppCountry:(CountryModel *)country
                                  inCountries:(NSArray<CountryCodeModel *> *)countries {
    if (!country || countries.count == 0) {
        return nil;
    }

    CountryCodeModel *byISO =
    [self pp_countryWithISOCode:PPSafeString(country.iso)
                     inCountries:countries];
    if (byISO) {
        return byISO;
    }

    return [self pp_countryWithPhoneCode:PPSafeString(country.countryCode)
                              inCountries:countries];
}

- (NSString *)pp_normalizedCountryLookupText:(NSString *)text {
    NSString *safe =
    [[PPSafeString(text) lowercaseString] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (safe.length == 0) {
        return @"";
    }

    NSCharacterSet *separators =
    [NSCharacterSet characterSetWithCharactersInString:@",،.-_/\\|()[]{}"];
    NSString *joined =
    [[safe componentsSeparatedByCharactersInSet:separators] componentsJoinedByString:@" "];
    NSArray<NSString *> *parts =
    [joined componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray<NSString *> *filtered = [NSMutableArray arrayWithCapacity:parts.count];
    for (NSString *part in parts) {
        if (part.length > 0) {
            [filtered addObject:part];
        }
    }
    return [filtered componentsJoinedByString:@" "];
}

- (BOOL)pp_locationText:(NSString *)locationText matchesCandidate:(NSString *)candidate {
    NSString *normalizedLocation = [self pp_normalizedCountryLookupText:locationText];
    NSString *normalizedCandidate = [self pp_normalizedCountryLookupText:candidate];
    if (normalizedLocation.length == 0 || normalizedCandidate.length == 0) {
        return NO;
    }

    return [normalizedLocation containsString:normalizedCandidate] ||
           [normalizedCandidate containsString:normalizedLocation];
}

- (CountryCodeModel *)pp_countryFromSavedHomeAreaInCountries:(NSArray<CountryCodeModel *> *)countries {
    if (countries.count == 0) {
        return nil;
    }

    NSString *savedArea =
    [[NSUserDefaults standardUserDefaults] stringForKey:kPPHomeNearbySelectedAreaNameDefaultsKey];
    if ([self pp_normalizedCountryLookupText:savedArea].length == 0) {
        return nil;
    }

    for (CountryModel *country in CitiesManager.shared.countries) {
        if ([self pp_locationText:savedArea matchesCandidate:country.enName] ||
            [self pp_locationText:savedArea matchesCandidate:country.arName]) {
            return [self pp_countryForAppCountry:country inCountries:countries];
        }

        for (CityModel *city in country.cities) {
            if ([self pp_locationText:savedArea matchesCandidate:city.enName] ||
                [self pp_locationText:savedArea matchesCandidate:city.arName]) {
                return [self pp_countryForAppCountry:country inCountries:countries];
            }

            for (StateModel *state in city.states) {
                if ([self pp_locationText:savedArea matchesCandidate:state.enName] ||
                    [self pp_locationText:savedArea matchesCandidate:state.arName]) {
                    return [self pp_countryForAppCountry:country inCountries:countries];
                }
            }
        }
    }

    return nil;
}

- (BOOL)pp_isValidISOCountryCode:(NSString *)isoCode {
    NSString *trimmed = [[PPSafeString(isoCode) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] uppercaseString];
    if (trimmed.length != 2) {
        return NO;
    }
    unichar c0 = [trimmed characterAtIndex:0];
    unichar c1 = [trimmed characterAtIndex:1];
    return (c0 >= 'A' && c0 <= 'Z' && c1 >= 'A' && c1 <= 'Z');
}

- (CountryCodeModel *)pp_resolveAutomaticCountryFromCountries:(NSArray<CountryCodeModel *> *)countries {
    if (countries.count == 0) {
        return nil;
    }

    NSInteger currentUserCountryID = UserManager.sharedManager.currentUser.CountryID;
    NSInteger savedCountryID = [[NSUserDefaults standardUserDefaults] integerForKey:@"CountryID"];
    NSString *currentUserMobile = UserManager.sharedManager.currentUser.MobileNo;
    if (currentUserMobile.length == 0) {
        currentUserMobile = [FIRAuth auth].currentUser.phoneNumber;
    }

    CountryCodeModel *resolved = [self pp_countryFromE164MobileNumber:currentUserMobile
                                                           inCountries:countries];
    if (resolved) {
        return resolved;
    }

    NSString *savedPhoneDialCode = [[NSUserDefaults standardUserDefaults]
                                    stringForKey:kPPAuthLastPhoneCountryDialCodeDefaultsKey];
    resolved = [self pp_countryWithPhoneCode:savedPhoneDialCode inCountries:countries];
    if (resolved) {
        return resolved;
    }

    CountryModel *currentCountry = CitiesManager.shared.CurrentCountry;
    NSString *rawCarrierISO = [GM getCurrentCountryFromCarrier];
    NSString *carrierISO = [self pp_isValidISOCountryCode:rawCarrierISO] ? rawCarrierISO : @"";
    NSString *localeISO = [[NSLocale currentLocale] objectForKey:NSLocaleCountryCode];

    if (carrierISO.length == 2) {
        resolved = [self pp_countryWithISOCode:carrierISO inCountries:countries];
    }
    if (!resolved && [self pp_isValidISOCountryCode:currentCountry.iso]) {
        resolved = [self pp_countryWithISOCode:PPSafeString(currentCountry.iso) inCountries:countries];
    }
    if (!resolved && [self pp_isValidISOCountryCode:localeISO]) {
        resolved = [self pp_countryWithISOCode:PPSafeString(localeISO) inCountries:countries];
    }
    if (!resolved) {
        resolved = [self pp_countryFromSavedHomeAreaInCountries:countries];
    }

    // CountryID is the residence/profile country, not necessarily the phone prefix.
    // Use it only after phone-specific and device-region signals have been exhausted.
    if (!resolved) {
        resolved = [self pp_countryWithID:currentUserCountryID inCountries:countries];
    }
    if (!resolved) {
        resolved = [self pp_countryWithID:savedCountryID inCountries:countries];
    }
    if (!resolved) {
        resolved = [self pp_countryWithPhoneCode:PPSafeString(currentCountry.countryCode)
                                     inCountries:countries];
    }
    if (!resolved) {
        resolved = [self pp_countryWithPhoneCode:self.defaultCountryCode
                                     inCountries:countries];
    }
    if (!resolved) {
        resolved = [self pp_countryWithISOCode:@"QA" inCountries:countries];
    }
    return resolved ?: countries.firstObject;
}

- (void)pp_applyCountryCodeToButton:(NSString *)countryCode {
    NSString *safePhoneCode = [self normalizedCountryCode:countryCode];
    if (safePhoneCode.length == 0) {
        return;
    }
    NSString *flag = PPSafeString(self.autoDetectedCountry.flag);
    NSString *displayTitle = flag.length > 0 ? [NSString stringWithFormat:@"%@ %@", flag, safePhoneCode] : safePhoneCode;
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    config.attributedTitle = [[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"\u2066%@\u2069", displayTitle]
        attributes:@{NSFontAttributeName: [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline] scaledFontForFont:[GM boldFontWithSize:17] maximumPointSize:23],
                     NSForegroundColorAttributeName: UIColor.ppTextPrimary}];
    config.image = [UIImage systemImageNamed:@"chevron.down" withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold]];
    config.imagePlacement = NSDirectionalRectEdgeTrailing;
    config.imagePadding = PPSpaceMD;
    config.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceSM, PPSpaceBase, PPSpaceSM, PPSpaceMD);
    config.baseForegroundColor = UIColor.secondaryLabelColor;
    self.countryCodePickerBtn.configuration = config;

    NSString *countryName = PPSafeString(self.autoDetectedCountry.country);
    self.countryCodePickerBtn.accessibilityLabel = countryName.length > 0
        ? [NSString stringWithFormat:@"%@, %@", countryName, safePhoneCode]
        : safePhoneCode;
}

- (NSArray<CountryCodeModel *> *)pp_countriesForSelection {
    return [GM getMiddleEastCountriesForLanguage:[Language currentLanguageCode]] ?: @[];
}

- (NSArray<CountryCodeModel *> *)pp_countriesSortedByDialLength {
    if (self.cachedCountriesByDialLength.count > 0) {
        return self.cachedCountriesByDialLength;
    }
    NSArray<CountryCodeModel *> *countries = [self pp_countriesForSelection];
    NSArray<CountryCodeModel *> *sorted = [countries sortedArrayUsingComparator:^NSComparisonResult(CountryCodeModel *a, CountryCodeModel *b) {
        NSString *dialA = [self normalizedPhoneDigitsFromRawInput:[self normalizedCountryCode:a.phoneCode] hasInvalidCharacters:NULL];
        NSString *dialB = [self normalizedPhoneDigitsFromRawInput:[self normalizedCountryCode:b.phoneCode] hasInvalidCharacters:NULL];
        if (dialA.length != dialB.length) {
            return dialA.length > dialB.length ? NSOrderedAscending : NSOrderedDescending;
        }
        return [dialA compare:dialB];
    }];
    self.cachedCountriesByDialLength = sorted;
    return sorted;
}

- (NSString *)pp_stripLeadingZeroTrunkDigits:(NSString *)digits {
    NSString *trimmed = digits ?: @"";
    while ([trimmed hasPrefix:@"0"] && trimmed.length > 0) {
        trimmed = [trimmed substringFromIndex:1];
    }
    return trimmed;
}

- (NSString *)pp_resolvePhoneInputFromRaw:(NSString *)rawInput
                         rebuiltFieldText:(NSString * _Nullable * _Nullable)rebuiltFieldText
                     hasInvalidCharacters:(BOOL * _Nullable)hasInvalidCharacters
                         didUpdateCountry:(BOOL * _Nullable)didUpdateCountry {
    NSCharacterSet *bidiAndSpace = [NSCharacterSet characterSetWithCharactersInString:@"\u200E\u200F\u202A\u202B\u202C\u202D\u202E\u2066\u2067\u2068\u2069\u00A0"];
    NSMutableString *cleanedInput = [NSMutableString string];
    NSString *trimmed = [rawInput ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    for (NSUInteger i = 0; i < trimmed.length; i++) {
        unichar ch = [trimmed characterAtIndex:i];
        if (![bidiAndSpace characterIsMember:ch]) {
            [cleanedInput appendFormat:@"%C", ch];
        }
    }

    BOOL hasLeadingPlus = [cleanedInput hasPrefix:@"+"];
    BOOL invalidFound = NO;
    NSString *rawDigits = [self normalizedPhoneDigitsFromRawInput:cleanedInput hasInvalidCharacters:&invalidFound];
    NSString *candidateDigits = rawDigits ?: @"";
    BOOL hasExplicitIntlPrefix = hasLeadingPlus || ([candidateDigits hasPrefix:@"00"] && candidateDigits.length > 4);
    while ((hasLeadingPlus || hasExplicitIntlPrefix) && [candidateDigits hasPrefix:@"00"] && candidateDigits.length > 4) {
        candidateDigits = [candidateDigits substringFromIndex:2];
    }

    NSString *currentDialCode = [self normalizedCountryCode:self.currentPhoneCode];
    NSString *currentDialDigits = [self normalizedPhoneDigitsFromRawInput:currentDialCode hasInvalidCharacters:NULL];
    NSUInteger minDigits = kPPMinimumPhoneDigits;
    NSUInteger maxDigits = 12;
    PPResolvePhoneBoundsForDialDigits(currentDialDigits, &minDigits, &maxDigits);

    BOOL updatedCountry = NO;
    NSString *fieldText = candidateDigits;
    if (hasLeadingPlus || hasExplicitIntlPrefix) {
        CountryCodeModel *matchedCountry = nil;
        NSString *matchedDialDigits = nil;
        NSString *matchedNational = nil;
        for (CountryCodeModel *country in [self pp_countriesSortedByDialLength]) {
            NSString *cDialDigits = [self normalizedPhoneDigitsFromRawInput:[self normalizedCountryCode:country.phoneCode] hasInvalidCharacters:NULL];
            if (cDialDigits.length > 0 && [candidateDigits hasPrefix:cDialDigits]) {
                NSString *rest = [self pp_stripLeadingZeroTrunkDigits:[candidateDigits substringFromIndex:cDialDigits.length]];
                if (rest.length >= kPPMinimumPhoneDigits) {
                    matchedCountry = country;
                    matchedDialDigits = cDialDigits;
                    matchedNational = rest;
                    break;
                }
            }
        }
        if (matchedCountry && matchedNational.length > 0) {
            NSString *newDialCode = [@"+" stringByAppendingString:matchedDialDigits];
            self.autoDetectedCountry = matchedCountry;
            if (![self.currentPhoneCode isEqualToString:newDialCode]) {
                self.currentPhoneCode = newDialCode;
                updatedCountry = YES;
            }
            fieldText = matchedNational;
        } else if (currentDialDigits.length > 0 && [candidateDigits hasPrefix:currentDialDigits]) {
            NSString *rest = [self pp_stripLeadingZeroTrunkDigits:[candidateDigits substringFromIndex:currentDialDigits.length]];
            if (rest.length > 0) {
                fieldText = rest;
            }
        }
    } else if (candidateDigits.length > maxDigits) {
        if (currentDialDigits.length > 0 && [candidateDigits hasPrefix:currentDialDigits]) {
            NSString *rest = [self pp_stripLeadingZeroTrunkDigits:[candidateDigits substringFromIndex:currentDialDigits.length]];
            if (rest.length >= kPPMinimumPhoneDigits) {
                fieldText = rest;
            }
        } else if (![candidateDigits hasPrefix:@"0"]) {
            for (CountryCodeModel *country in [self pp_countriesSortedByDialLength]) {
                NSString *cDialDigits = [self normalizedPhoneDigitsFromRawInput:[self normalizedCountryCode:country.phoneCode] hasInvalidCharacters:NULL];
                if (cDialDigits.length == 0 || ![candidateDigits hasPrefix:cDialDigits]) {
                    continue;
                }
                NSString *rest = [self pp_stripLeadingZeroTrunkDigits:[candidateDigits substringFromIndex:cDialDigits.length]];
                NSUInteger cMin = kPPMinimumPhoneDigits;
                NSUInteger cMax = 12;
                PPResolvePhoneBoundsForDialDigits(cDialDigits, &cMin, &cMax);
                if (rest.length >= cMin && rest.length <= cMax) {
                    NSString *newDialCode = [@"+" stringByAppendingString:cDialDigits];
                    self.autoDetectedCountry = country;
                    if (![self.currentPhoneCode isEqualToString:newDialCode]) {
                        self.currentPhoneCode = newDialCode;
                        updatedCountry = YES;
                    }
                    fieldText = rest;
                    break;
                }
            }
        }
    }

    NSString *significantDigits = [self pp_stripLeadingZeroTrunkDigits:fieldText];
    if (rebuiltFieldText) {
        *rebuiltFieldText = fieldText;
    }
    if (hasInvalidCharacters) {
        *hasInvalidCharacters = invalidFound;
    }
    if (didUpdateCountry) {
        *didUpdateCountry = updatedCountry;
    }
    return significantDigits;
}

- (void)handlePhoneFieldChanged:(UITextField *)textField {
    NSString *rebuiltField = nil;
    BOOL hasInvalid = NO;
    BOOL updatedCountry = NO;
    NSString *significantDigits = [self pp_resolvePhoneInputFromRaw:textField.text
                                                   rebuiltFieldText:&rebuiltField
                                               hasInvalidCharacters:&hasInvalid
                                                   didUpdateCountry:&updatedCountry];
    if (rebuiltField && ![textField.text isEqualToString:rebuiltField]) {
        textField.text = rebuiltField;
    }
    if (updatedCountry) {
        [self pp_applyCountryCodeToButton:self.currentPhoneCode];
    }
    self.normalizedPhoneDigits = significantDigits;
    self.phoneInputHasInvalidCharacters = hasInvalid;
    [self updateContinuePhoneButtonState];
}

- (void)refreshPhoneLiveState {
    NSString *countryCode = [self normalizedCountryCode:self.currentPhoneCode];
    NSString *dialDigits = [self normalizedPhoneDigitsFromRawInput:countryCode hasInvalidCharacters:NULL];
    NSUInteger minDigits = kPPMinimumPhoneDigits;
    NSUInteger maxDigits = 12;
    PPResolvePhoneBoundsForDialDigits(dialDigits, &minDigits, &maxDigits);

    NSString *digits = self.normalizedPhoneDigits ?: @"";
    BOOL hasText = self.phoneNumberField.text.length > 0;
    BOOL tooLong = (digits.length > maxDigits) || ((dialDigits.length + digits.length) > kPPMaxE164TotalDigits);
    self.phoneInputIsTooLong = tooLong;

    BOOL showErrorChrome = self.phoneInputHasInvalidCharacters || tooLong;
    BOOL focused = self.phoneNumberField.isFirstResponder;
    self.phoneStack.backgroundColor = focused ? UIColor.systemBackgroundColor : UIColor.secondarySystemBackgroundColor;
    self.phoneStack.layer.borderWidth = showErrorChrome || focused ? 1.65 : (UIAccessibilityDarkerSystemColorsEnabled() ? 1 : 0);
    [self.phoneStack pp_setBorderColor:showErrorChrome ? UIColor.systemRedColor : (focused ? [PPAuthScaffoldView onboardingTint] : UIColor.separatorColor)];
    BOOL incomplete = hasText && digits.length < minDigits;
    self.phoneLiveLabel.hidden = !showErrorChrome && !incomplete;

    if (self.phoneInputHasInvalidCharacters) {
        self.phoneLiveLabel.text = kLang(@"auth_phone_digits_only");
    } else if (tooLong) {
        self.phoneLiveLabel.text = kLang(@"auth_phone_error_too_long");
    } else {
        self.phoneLiveLabel.text = incomplete ? kLang(@"auth_onboard_length") : nil;
    }
    self.phoneLiveLabel.textColor = showErrorChrome ? UIColor.systemRedColor : [PPAuthScaffoldView onboardingTint];
}

- (void)pp_lockCountryCodePicker {
    self.countryCodePickerBtn.enabled = NO;
    self.countryCodePickerBtn.userInteractionEnabled = NO;
    self.countryCodePickerBtn.accessibilityHint = kLang(@"auth_country_code_auto_selected");
}

- (NSString *)pp_joinedErrorTextForError:(NSError *)error {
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
            NSString *nested = [self pp_joinedErrorTextForError:(NSError *)value];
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

- (NSString *)pp_localizedAuthMessageForError:(NSError *)error fallbackKey:(NSString *)fallbackKey {
    NSError *authError = [self pp_resolvedFirebaseAuthErrorIn:error];
    NSString *joined = [self pp_joinedErrorTextForError:error];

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
            case FIRAuthErrorCodeMissingPhoneNumber:
                return kLang(@"auth_phone_required_message");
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
    if ([joined containsString:@"missing_phone"] || [joined containsString:@"missing phone"]) {
        return kLang(@"auth_phone_required_message");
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
    if ([joined containsString:@"cancel"]) {
        return kLang(@"auth_error_message");
    }

    NSString *fallback = fallbackKey.length > 0 ? kLang(fallbackKey) : nil;
    return fallback.length > 0 ? fallback : kLang(@"auth_error_message");
}

- (NSString *)normalizedPhoneDigitsFromRawInput:(NSString *)rawInput hasInvalidCharacters:(BOOL *)hasInvalidCharacters {
    NSCharacterSet *formattingSet = [NSCharacterSet characterSetWithCharactersInString:@" -().+/\u00A0\u200E\u200F\u202A\u202B\u202C\u202D\u202E\u2066\u2067\u2068\u2069"];
    NSString *trimmed = [rawInput ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSCharacterSet *digitsSet = [NSCharacterSet decimalDigitCharacterSet];
    NSMutableString *digits = [NSMutableString string];
    BOOL invalidCharacterFound = NO;
    
    for (NSUInteger i = 0; i < trimmed.length; i++) {
        unichar ch = [trimmed characterAtIndex:i];
        if (ch >= '0' && ch <= '9') {
            [digits appendFormat:@"%C", ch];
        } else if (ch >= 0x0660 && ch <= 0x0669) {
            [digits appendFormat:@"%c", (char)('0' + (ch - 0x0660))];
        } else if (ch >= 0x06F0 && ch <= 0x06F9) {
            [digits appendFormat:@"%c", (char)('0' + (ch - 0x06F0))];
        } else if ([digitsSet characterIsMember:ch]) {
            NSString *rawDigit = [NSString stringWithFormat:@"%C", ch];
            NSString *latinDigit = [rawDigit stringByApplyingTransform:NSStringTransformToLatin reverse:NO] ?: rawDigit;
            unichar normalized = latinDigit.length > 0 ? [latinDigit characterAtIndex:0] : 0;
            if (normalized >= '0' && normalized <= '9') {
                [digits appendFormat:@"%C", normalized];
            } else {
                invalidCharacterFound = YES;
            }
        } else if ([formattingSet characterIsMember:ch]) {
            if (ch == '+' && (i > 0 || digits.length > 0)) {
                invalidCharacterFound = YES;
            }
        } else {
            invalidCharacterFound = YES;
        }
    }
    
    if (hasInvalidCharacters) {
        *hasInvalidCharacters = invalidCharacterFound;
    }
    return digits;
}

- (void)updateContinuePhoneButtonState {
    BOOL onCooldown = self.phoneCooldownRemaining > 0;
    BOOL isAuthLocked = self.isAuthenticating;
    BOOL hasInvalidCharacters = NO;
    BOOL updatedCountry = NO;
    NSString *digits = [self pp_resolvePhoneInputFromRaw:self.phoneNumberField.text
                                        rebuiltFieldText:NULL
                                    hasInvalidCharacters:&hasInvalidCharacters
                                        didUpdateCountry:&updatedCountry];
    if (updatedCountry) {
        [self pp_applyCountryCodeToButton:self.currentPhoneCode];
    }
    NSString *countryCode = [self normalizedCountryCode:self.currentPhoneCode];
    NSString *dialDigits = [self normalizedPhoneDigitsFromRawInput:countryCode hasInvalidCharacters:NULL];
    NSUInteger minDigits = kPPMinimumPhoneDigits;
    NSUInteger maxDigits = 12;
    PPResolvePhoneBoundsForDialDigits(dialDigits, &minDigits, &maxDigits);

    self.normalizedPhoneDigits = digits;
    self.phoneInputHasInvalidCharacters = hasInvalidCharacters;
    BOOL tooLong = (digits.length > maxDigits) || ((dialDigits.length + digits.length) > kPPMaxE164TotalDigits);
    self.phoneInputIsTooLong = tooLong;

    BOOL hasValidPhone = (digits.length >= minDigits && !tooLong && !hasInvalidCharacters);
    BOOL enabled = !onCooldown && !isAuthLocked && hasValidPhone;
    NSString *title = kLang(@"auth_onboard_send");
    if (onCooldown) title = [NSString stringWithFormat:kLang(@"auth_onboard_cooldown"), title, (long)self.phoneCooldownRemaining];
    [PPAuthScaffoldView styleOnboardingAction:self.continuePhoneButton title:title enabled:enabled loading:self.isRequestingPhoneVerification];
    [self refreshPhoneLiveState];
}

- (void)pp_nudgePhoneFieldInvalidFeedback {
    UINotificationFeedbackGenerator *haptic = [[UINotificationFeedbackGenerator alloc] init];
    [haptic notificationOccurred:UINotificationFeedbackTypeError];
    if (self.phoneLiveLabel.text.length > 0) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, self.phoneLiveLabel.text);
    }
    if (!self.phoneNumberField || UIAccessibilityIsReduceMotionEnabled()) {
        return;
    }
    CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
    shake.values = @[@0, @10, @-10, @6, @-4, @0];
    shake.keyTimes = @[@0, @0.2, @0.45, @0.7, @0.88, @1];
    shake.duration = 0.28;
    shake.additive = YES;
    [self.phoneNumberField.layer addAnimation:shake forKey:@"pp.phone.invalid"];
}

- (void)startPhoneSMSCooldown {
    [self.phoneCooldownTimer invalidate];
    self.phoneCooldownTimer = nil;
    self.phoneCooldownRemaining = (NSInteger)kPPSMSCooldownSeconds;
    [self updateContinuePhoneButtonState];

    __weak typeof(self) weakSelf = self;
    self.phoneCooldownTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer * _Nonnull timer) {
        PPDispatchMain(^{
            if (!weakSelf) {
                [timer invalidate];
                return;
            }
            weakSelf.phoneCooldownRemaining -= 1;
            if (weakSelf.phoneCooldownRemaining <= 0) {
                weakSelf.phoneCooldownRemaining = 0;
                [weakSelf.phoneCooldownTimer invalidate];
                weakSelf.phoneCooldownTimer = nil;
            }
            [weakSelf updateContinuePhoneButtonState];
        });
    }];
}

- (void)resetPhoneSMSCooldown {
    [self.phoneCooldownTimer invalidate];
    self.phoneCooldownTimer = nil;
    self.phoneCooldownRemaining = 0;
    [self updateContinuePhoneButtonState];
}
- (void)handlePhoneSignIn {
    NSString *rebuiltField = nil;
    BOOL hasInvalidCharacters = NO;
    BOOL didUpdateCountry = NO;
    NSString *phoneDigits = [self pp_resolvePhoneInputFromRaw:self.phoneNumberField.text
                                             rebuiltFieldText:&rebuiltField
                                         hasInvalidCharacters:&hasInvalidCharacters
                                             didUpdateCountry:&didUpdateCountry];
    if (rebuiltField && ![self.phoneNumberField.text isEqualToString:rebuiltField]) {
        self.phoneNumberField.text = rebuiltField;
    }
    if (didUpdateCountry) {
        [self pp_persistPhoneCountryFromMobileNumber:
            [NSString stringWithFormat:@"%@%@", self.currentPhoneCode, phoneDigits]];
        [self pp_applyCountryCodeToButton:self.currentPhoneCode];
    }

    NSString *countryCode = [self normalizedCountryCode:self.currentPhoneCode];
    NSString *dialDigits = [self normalizedPhoneDigitsFromRawInput:countryCode hasInvalidCharacters:NULL];
    NSUInteger minDigits = kPPMinimumPhoneDigits;
    NSUInteger maxDigits = 12;
    PPResolvePhoneBoundsForDialDigits(dialDigits, &minDigits, &maxDigits);

    self.normalizedPhoneDigits = phoneDigits;
    self.phoneInputHasInvalidCharacters = hasInvalidCharacters;
    self.phoneInputIsTooLong = (phoneDigits.length > maxDigits) || ((dialDigits.length + phoneDigits.length) > kPPMaxE164TotalDigits);
    [self refreshPhoneLiveState];

    if (phoneDigits.length == 0) {
        [self pp_nudgePhoneFieldInvalidFeedback];
        [PPAlertHelper showWarningIn:self
                               title:kLang(@"auth_phone_required_title")
                            subtitle:kLang(@"auth_phone_required_message")];
        return;
    }

    if (hasInvalidCharacters) {
        [self pp_nudgePhoneFieldInvalidFeedback];
        [PPAlertHelper showWarningIn:self
                               title:kLang(@"auth_error_title")
                            subtitle:kLang(@"auth_phone_digits_only")];
        return;
    }

    if (self.phoneInputIsTooLong) {
        [self pp_nudgePhoneFieldInvalidFeedback];
        [PPAlertHelper showWarningIn:self
                               title:kLang(@"auth_error_title")
                            subtitle:kLang(@"auth_phone_error_too_long")];
        return;
    }

    if (phoneDigits.length < minDigits) {
        [self pp_nudgePhoneFieldInvalidFeedback];
        [PPAlertHelper showWarningIn:self
                               title:kLang(@"auth_error_title")
                            subtitle:kLang(@"auth_phone_error_too_short")];
        return;
    }

    NSString *fullNumber = [NSString stringWithFormat:@"%@%@", countryCode, phoneDigits];
    self.normalizedPhoneDigits = phoneDigits;
    self.currentPhoneCode = countryCode;
    self.isAuthenticating = YES;
    self.isRequestingPhoneVerification = YES;
    self.phoneVerificationRequestToken += 1;
    NSUInteger requestToken = self.phoneVerificationRequestToken;
    [self updateContinuePhoneButtonState];

    [PPHUD showIndeterminateIn:self.view
                          title:kLang(@"auth_sending_code_title")
                       subtitle:nil];
    [self setInteractionEnabled:NO];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kPPPhoneVerificationStartTimeoutSeconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self ||
            !self.isRequestingPhoneVerification ||
            self.phoneVerificationRequestToken != requestToken) {
            return;
        }

        self.phoneVerificationRequestToken += 1;
        self.isRequestingPhoneVerification = NO;
        self.isAuthenticating = NO;
        [self setInteractionEnabled:YES];
        [self updateContinuePhoneButtonState];
        [PPHUD dismiss];

        NSString *timeoutMessage = kLang(@"connection_timeout_message") ?: kLang(@"auth_network_error_message") ?: @"Please check your connection and try again.";
        NSError *timeoutError = [NSError errorWithDomain:@"PPAuth.PhoneVerification"
                                                    code:1005
                                                userInfo:@{NSLocalizedDescriptionKey: timeoutMessage}];
        [self notifySignInFailure:timeoutError];
        [PPAlertHelper showErrorIn:self
                             title:kLang(@"auth_sending_code_failed_title")
                          subtitle:timeoutMessage];
    });

    [[FIRPhoneAuthProvider provider] verifyPhoneNumber:fullNumber
                                            UIDelegate:nil
                                            completion:^(NSString * _Nullable verificationID, NSError * _Nullable error) {
        PPDispatchMain(^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || strongSelf.phoneVerificationRequestToken != requestToken) {
                return;
            }
            strongSelf.isRequestingPhoneVerification = NO;
            [PPHUD dismiss];
            strongSelf.isAuthenticating = NO;
            [strongSelf setInteractionEnabled:YES];
            [strongSelf updateContinuePhoneButtonState];

            if (error) {
                [strongSelf notifySignInFailure:error];
                [PPAlertHelper showErrorIn:strongSelf
                                     title:kLang(@"auth_sending_code_failed_title")
                                  subtitle:[strongSelf pp_localizedAuthMessageForError:error
                                                                           fallbackKey:@"auth_sending_code_failed_message"]];
                return;
            }
            if (verificationID.length == 0) {
                NSError *verificationError = [NSError errorWithDomain:@"PPAuth"
                                                                 code:1001
                                                             userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_verification_start_failed")}];
                [strongSelf notifySignInFailure:verificationError];
                [PPAlertHelper showErrorIn:strongSelf
                                     title:kLang(@"auth_sending_code_failed_title")
                                  subtitle:kLang(@"auth_verification_start_failed")];
                return;
            }

            strongSelf.verificationID = verificationID;
            [strongSelf startPhoneSMSCooldown];

            [strongSelf promptForVerificationCode];
        });
    }];
}


- (void)startAppleSignInFlowResetRetry:(BOOL)resetRetry {
    if (self.isAuthenticating) {
        return;
    }
    if (resetRetry) {
        self.appleSignInRetryCount = 0;
    }
    self.isAuthenticating = YES;
    [self setInteractionEnabled:NO];
    [self updateContinuePhoneButtonState];
    
    if (@available(iOS 13.0, *)) {
        NSString *nonce = [self randomNonce:32];
        self.currentNonce = nonce;
        
        ASAuthorizationAppleIDProvider *appleProvider = [[ASAuthorizationAppleIDProvider alloc] init];
        ASAuthorizationAppleIDRequest *request = [appleProvider createRequest];
        request.requestedScopes = @[ASAuthorizationScopeFullName, ASAuthorizationScopeEmail];
        request.nonce = [self stringBySha256HashingString:nonce];
        
        ASAuthorizationController *controller = [[ASAuthorizationController alloc] initWithAuthorizationRequests:@[request]];
        controller.delegate = self;
        controller.presentationContextProvider = self;
        [controller performRequests];
    } else {
        self.isAuthenticating = NO;
        [self setInteractionEnabled:YES];
        [self updateContinuePhoneButtonState];
        NSError *iosVersionError = [NSError errorWithDomain:@"PPAuth"
                                                       code:1005
                                                   userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_apple_requires_ios13")}];
        [self notifySignInFailure:iosVersionError];
        [PPAlertHelper showWarningIn:self
                               title:kLang(@"auth_error_title")
                            subtitle:kLang(@"auth_apple_requires_ios13")];
    }
}

- (void)handleAppleSignIn {
    [self startAppleSignInFlowResetRetry:YES];
}

- (nullable NSString *)pp_googleClientIDFromReversedScheme:(NSString *)scheme
{
    if (![scheme isKindOfClass:[NSString class]] || ![scheme hasPrefix:kPPGoogleReversedClientIDPrefix]) {
        return nil;
    }
    NSString *suffix = [scheme substringFromIndex:kPPGoogleReversedClientIDPrefix.length];
    if (suffix.length == 0) {
        return nil;
    }
    return [NSString stringWithFormat:@"%@%@", suffix, kPPGoogleClientIDSuffix];
}

- (NSString *)pp_trimmedGoogleConfigString:(id)value
{
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }
    return [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (nullable NSString *)pp_googleServerClientID
{
    NSDictionary *info = NSBundle.mainBundle.infoDictionary ?: @{};
    NSString *serverClientID = [self pp_trimmedGoogleConfigString:info[kPPGoogleSignInServerClientIDKey]];
    if ([serverClientID hasSuffix:kPPGoogleClientIDSuffix]) {
        return serverClientID;
    }
    return nil;
}

- (nullable GIDConfiguration *)pp_googleConfigurationForClientID:(NSString *)clientID
{
    NSString *safeClientID = [self pp_trimmedGoogleConfigString:clientID];
    if (safeClientID.length == 0) {
        return nil;
    }

    NSString *serverClientID = [self pp_googleServerClientID];
    if (serverClientID.length > 0 && ![serverClientID isEqualToString:safeClientID]) {
        return [[GIDConfiguration alloc] initWithClientID:safeClientID serverClientID:serverClientID];
    }
    return [[GIDConfiguration alloc] initWithClientID:safeClientID];
}

- (BOOL)pp_configureGoogleSignInForClientID:(NSString *)clientID
{
    GIDConfiguration *configuration = [self pp_googleConfigurationForClientID:clientID];
    if (!configuration) {
        return NO;
    }
    // GIDSignIn.sharedInstance.configuration removed to preserve App Check
    return YES;
}

- (NSString *)pp_redactedGoogleClientIDForLog:(NSString *)clientID
{
    NSString *safeClientID = [self pp_trimmedGoogleConfigString:clientID];
    if (safeClientID.length <= 12) {
        return safeClientID.length ? @"configured" : @"missing";
    }
    return [NSString stringWithFormat:@"...%@", [safeClientID substringFromIndex:safeClientID.length - 12]];
}

- (NSString *)pp_safeAuthUIDForLog:(FIRUser *)user {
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

- (NSArray<NSString *> *)pp_googleClientIDCandidates
{
    NSDictionary *info = NSBundle.mainBundle.infoDictionary ?: @{};
    NSMutableOrderedSet<NSString *> *candidates = [NSMutableOrderedSet orderedSet];

    NSString *gidClientID = [self pp_trimmedGoogleConfigString:info[kPPGoogleSignInClientIDKey]];
    if (gidClientID.length > 0) {
        [candidates addObject:gidClientID];
    }
    NSString *firebaseClientID = [self pp_trimmedGoogleConfigString:[FIRApp defaultApp].options.clientID];
    if (firebaseClientID.length > 0) {
        [candidates addObject:firebaseClientID];
    }

    NSMutableSet<NSString *> *urlTypeSchemes = [NSMutableSet set];
    id urlTypes = info[@"CFBundleURLTypes"];
    if ([urlTypes isKindOfClass:[NSArray class]]) {
        for (id urlType in (NSArray *)urlTypes) {
            if (![urlType isKindOfClass:[NSDictionary class]]) {
                continue;
            }
            NSDictionary *urlTypeDict = (NSDictionary *)urlType;
            NSArray *schemes = [urlTypeDict[@"CFBundleURLSchemes"] isKindOfClass:[NSArray class]] ? urlTypeDict[@"CFBundleURLSchemes"] : @[];
            for (id schemeObj in schemes) {
                if (![schemeObj isKindOfClass:[NSString class]]) {
                    continue;
                }
                NSString *scheme = (NSString *)schemeObj;
                if ([scheme hasPrefix:kPPGoogleReversedClientIDPrefix]) {
                    [urlTypeSchemes addObject:scheme];
                    NSString *candidate = [self pp_googleClientIDFromReversedScheme:scheme];
                    if (candidate.length > 0) {
                        [candidates addObject:[self pp_trimmedGoogleConfigString:candidate]];
                    }
                }
            }
        }
    }

    NSMutableArray<NSString *> *result = [NSMutableArray array];
    for (NSString *candidate in candidates) {
        NSString *trimmed = [self pp_trimmedGoogleConfigString:candidate];
        if (trimmed.length == 0) {
            continue;
        }
        if (![trimmed hasSuffix:kPPGoogleClientIDSuffix]) {
            continue;
        }
        NSString *prefix = [trimmed stringByReplacingOccurrencesOfString:kPPGoogleClientIDSuffix withString:@""];
        NSString *reversedScheme = [NSString stringWithFormat:@"%@%@", kPPGoogleReversedClientIDPrefix, prefix];
        if (![urlTypeSchemes containsObject:reversedScheme]) {
            continue;
        }
        if (trimmed.length > 0) {
            [result addObject:trimmed];
        }
    }
    return result.copy;
}

- (BOOL)pp_googleErrorIndicatesOAuthAssertionFailure:(NSError *)error
{
    if (!error) {
        return NO;
    }
    NSMutableArray<NSString *> *messages = [NSMutableArray array];
    if (error.localizedDescription.length > 0) {
        [messages addObject:error.localizedDescription];
    }
    for (id value in (error.userInfo ?: @{}).allValues) {
        if ([value isKindOfClass:NSString.class]) {
            [messages addObject:(NSString *)value];
        }
    }
    NSString *joined = [[messages componentsJoinedByString:@" "] lowercaseString];
    return ([joined containsString:@"token failed"] ||
            [joined containsString:@"authenticity"] ||
            [joined containsString:@"client_assertion"] ||
            [joined containsString:@"client assertion"] ||
            [joined containsString:@"app check"]);
}

- (BOOL)pp_googleErrorIndicatesWrongClientType:(NSError *)error
{
    if (!error) {
        return NO;
    }
    NSString *msg = [error.localizedDescription lowercaseString];
    if ([msg containsString:@"invalid_request"] &&
        ([msg containsString:@"web client"] ||
         [msg containsString:@"custom scheme"] ||
         [msg containsString:@"authorization error"])) {
        return YES;
    }
    NSDictionary *userInfo = error.userInfo ?: @{};
    for (id value in userInfo.allValues) {
        if (![value isKindOfClass:NSString.class]) continue;
        NSString *lower = [(NSString *)value lowercaseString];
        if ([lower containsString:@"web client"] || [lower containsString:@"custom scheme"]) {
            return YES;
        }
    }
    return NO;
}

- (BOOL)pp_isGoogleSignInCancellationError:(NSError *)error
{
    return (error &&
            [error.domain isEqualToString:kGIDSignInErrorDomain] &&
            error.code == kGIDSignInErrorCodeCanceled);
}

- (NSString *)pp_googleDisplayMessageForError:(NSError *)error
{
    if (error.code == kPPGoogleSignInConfigMissingCode) {
        return kLang(@"error_google_signin_client_config_missing");
    }
    if ([self pp_googleErrorIndicatesOAuthAssertionFailure:error]) {
        return kLang(@"auth_google_failed_message");
    }
    return [self pp_localizedAuthMessageForError:error fallbackKey:@"auth_google_failed_message"];
}

- (void)pp_resetGoogleSignInLoadingState
{
    [PPHUD dismiss];
    self.isAuthenticating = NO;
    [self setInteractionEnabled:YES];
    [self updateContinuePhoneButtonState];
}

- (void)pp_finishGoogleSignInWithError:(NSError *)error
{
    [self pp_resetGoogleSignInLoadingState];
    [self notifySignInFailure:error];
    [PPAlertHelper showErrorIn:self
                         title:kLang(@"auth_google_failed_title")
                      subtitle:[self pp_googleDisplayMessageForError:error]];
}

- (void)pp_startGoogleSignInWithCandidates:(NSArray<NSString *> *)candidates
                                     index:(NSUInteger)index
{
    if (index >= candidates.count) {
        NSError *missingConfigError = [NSError errorWithDomain:@"PPAuth"
                                                          code:kPPGoogleSignInConfigMissingCode
                                                      userInfo:@{NSLocalizedDescriptionKey: kLang(@"error_google_signin_client_config_missing")}];
        [self pp_finishGoogleSignInWithError:missingConfigError];
        return;
    }

    NSString *clientID = [self pp_trimmedGoogleConfigString:candidates[index]];
    if (clientID.length == 0) {
        [self pp_startGoogleSignInWithCandidates:candidates index:index + 1];
        return;
    }
    if (![self pp_configureGoogleSignInForClientID:clientID]) {
        [self pp_startGoogleSignInWithCandidates:candidates index:index + 1];
        return;
    }

    PPAuthDebugLog(@"[GoogleSignIn] Attempt %lu using client ID %@", (unsigned long)(index + 1), [self pp_redactedGoogleClientIDForLog:clientID]);
    PPAuthDebugLog(@"[GoogleSignIn] Configuration — clientID: %@ | serverClientID: %@ | redirectURI scheme: com.googleusercontent.apps.%@",
                   GIDSignIn.sharedInstance.configuration.clientID,
                   GIDSignIn.sharedInstance.configuration.serverClientID ?: @"(none)",
                   [clientID stringByReplacingOccurrencesOfString:@".apps.googleusercontent.com" withString:@""]);

    __weak typeof(self) weakSelf = self;
    [GIDSignIn.sharedInstance signInWithPresentingViewController:self
                                                            hint:nil
                                                      completion:^(GIDSignInResult *_Nullable signInResult,
                                                                   NSError *_Nullable error) {
        PPDispatchMain(^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) {
                return;
            }
            if (error) {
                PPAuthDebugLog(@"[GoogleSignIn] Error domain=%@ code=%ld description=%@ userInfo=%@",
                               error.domain, (long)error.code, error.localizedDescription, error.userInfo);
                if ([self pp_isGoogleSignInCancellationError:error]) {
                    [self pp_resetGoogleSignInLoadingState];
                    return;
                }
                if ([self pp_googleErrorIndicatesWrongClientType:error] && (index + 1) < candidates.count) {
                    [self pp_startGoogleSignInWithCandidates:candidates index:index + 1];
                    return;
                }
                [self pp_finishGoogleSignInWithError:error];
                return;
            }
            if (!signInResult.user) {
                NSError *googleUserError = [NSError errorWithDomain:@"PPAuth"
                                                               code:1006
                                                           userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_google_account_unavailable_message")}];
                [self pp_finishGoogleSignInWithError:googleUserError];
                return;
            }
            [self handleGoogleAuthResult:signInResult.user];
        });
    }];
}

- (void)handleGoogleSignIn {
    if (self.isAuthenticating) {
        return;
    }
    NSArray<NSString *> *candidates = [self pp_googleClientIDCandidates];
    if (candidates.count == 0) {
        NSError *missingConfigError = [NSError errorWithDomain:@"PPAuth"
                                                          code:kPPGoogleSignInConfigMissingCode
                                                      userInfo:@{NSLocalizedDescriptionKey: kLang(@"error_google_signin_client_config_missing")}];
        [self notifySignInFailure:missingConfigError];
        [PPAlertHelper showErrorIn:self
                             title:kLang(@"auth_google_failed_title")
                          subtitle:[self pp_googleDisplayMessageForError:missingConfigError]];
        return;
    }

    self.isAuthenticating = YES;
    [self setInteractionEnabled:NO];
    [self updateContinuePhoneButtonState];
    
    [PPHUD showIndeterminateIn:self.view
                          title:kLang(@"auth_google_connecting_title")
                       subtitle:nil];

    [self pp_startGoogleSignInWithCandidates:candidates index:0];
}


- (void)handleClose {
    if (self.signInCancelled) {
        self.signInCancelled();
    }
    UIViewController *dismissTarget = self.navigationController ?: self;
    [dismissTarget dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - Verification Flow

- (void)promptForVerificationCode {
    NSString *fullPhone = [NSString stringWithFormat:@"%@%@",
                           self.currentPhoneCode ?: @"",
                           self.normalizedPhoneDigits ?: @""];
    PPAuthDebugLog(@"[Auth][OTP] Presenting verification | phoneLength=%lu navVC=%@ presentedVC=%@",
                   (unsigned long)fullPhone.length,
                   NSStringFromClass(self.navigationController.class),
                   NSStringFromClass(self.presentedViewController.class));
    PPVerificationCodeViewController *vc =
    [[PPVerificationCodeViewController alloc] initWithPhone:fullPhone];
    vc.verificationID = self.verificationID;
    __weak typeof(self) weakSelf = self;
    __weak PPVerificationCodeViewController *weakVerificationVC = vc;
    vc.onAuthResultSuccess = ^(FIRAuthDataResult *authResult) {
        PPDispatchMain(^{
            if (!weakSelf) {
                return;
            }
            PPAuthDebugLog(@"[Auth][OTP] Authentication callback received | hasUser=%d", authResult.user.uid.length > 0);
            [PPHUD dismiss];
            [weakSelf handleSuccessfulAuth:authResult method:PPSignInMethodPhone];
        });
    };
    vc.onResendRequested = ^(PPVerificationResendCompletion completion) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            if (completion) {
                NSError *deallocatedError = [NSError errorWithDomain:@"PPAuth"
                                                                code:1002
                                                            userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_session_expired_message")}];
                completion(NO, deallocatedError);
            }
            return;
        }
        NSString *safeFullPhone = [NSString stringWithFormat:@"%@%@",
                                   strongSelf.currentPhoneCode ?: @"",
                                   strongSelf.normalizedPhoneDigits ?: @""];
        PPAuthDebugLog(@"[Auth][OTP] Resend requested | phoneLength=%lu", (unsigned long)safeFullPhone.length);
        [strongSelf resendVerificationCodeForPhone:safeFullPhone completion:^(BOOL success, NSError * _Nullable error) {
            PPVerificationCodeViewController *verificationVC = weakVerificationVC;
            if (success) {
                verificationVC.verificationID = strongSelf.verificationID;
            }
            if (completion) {
                completion(success, error);
            }
        }];
    };
    vc.onBackRequested = ^{
        PPDispatchMain(^{
            if (!weakSelf) return;
            PPAuthDebugLog(@"[Auth][OTP] Back requested");
            [weakSelf resetPhoneSMSCooldown];
        });
    };

    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    if (self.navigationController) {
        PPAuthDebugLog(@"[Auth][OTP] Pushing verification controller");
        [self.navigationController pushViewController:vc animated:YES];
    } else {
        PPAuthDebugLog(@"[Auth][OTP] Presenting verification controller modally");
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.navigationBarHidden = NO;
        nav.modalPresentationStyle = UIModalPresentationFullScreen;
        [self presentViewController:nav animated:YES completion:nil];
    }
}

- (void)resendVerificationCodeForPhone:(NSString *)fullPhone
                            completion:(PPVerificationResendCompletion)completion {
    if (fullPhone.length == 0) {
        if (completion) {
            NSError *invalidPhoneError = [NSError errorWithDomain:@"PPAuth"
                                                             code:1003
                                                         userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_phone_error_invalid")}];
            completion(NO, invalidPhoneError);
        }
        return;
    }
    
    [[FIRPhoneAuthProvider provider] verifyPhoneNumber:fullPhone
                                            UIDelegate:nil
                                            completion:^(NSString * _Nullable verificationID, NSError * _Nullable error) {
        PPDispatchMain(^{
            if (error) {
                if (completion) {
                    NSError *displayError = [NSError errorWithDomain:error.domain ?: @"PPAuth"
                                                                 code:error.code
                                                             userInfo:@{
                        NSLocalizedDescriptionKey: [self pp_localizedAuthMessageForError:error
                                                                             fallbackKey:@"auth_sending_code_failed_message"],
                        NSUnderlyingErrorKey: error
                    }];
                    completion(NO, displayError);
                }
                return;
            }
            if (verificationID.length == 0) {
                if (completion) {
                    NSError *verificationError = [NSError errorWithDomain:@"PPAuth"
                                                                     code:1004
                                                                 userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_resend_code_failed_message")}];
                    completion(NO, verificationError);
                }
                return;
            }
            
            self.verificationID = verificationID;
            [self startPhoneSMSCooldown];
            
            if (completion) {
                completion(YES, nil);
            }
        });
    }];
}



#pragma mark - Social Auth Handlers

- (void)handleGoogleAuthResult:(GIDGoogleUser *)user {
    NSString *idToken = user.idToken.tokenString;
    NSString *accessToken = user.accessToken.tokenString;
    
    if (!idToken || !accessToken) {
        [PPHUD dismiss];
        self.isAuthenticating = NO;
        [self setInteractionEnabled:YES];
        [self updateContinuePhoneButtonState];
        NSError *googleTokenError = [NSError errorWithDomain:@"PPAuth"
                                                        code:1007
                                                    userInfo:@{NSLocalizedDescriptionKey: kLang(@"google_no_token_message")}];
        [self notifySignInFailure:googleTokenError];
        [PPAlertHelper showErrorIn:self
                             title:kLang(@"google_no_token_title")
                          subtitle:kLang(@"google_no_token_message")];
        return;
    }
    
    FIRAuthCredential *credential =
        [FIRGoogleAuthProvider credentialWithIDToken:idToken
                                         accessToken:accessToken];
    
    [[FIRAuth auth] signInWithCredential:credential
                              completion:^(FIRAuthDataResult * _Nullable authResult,
                                           NSError * _Nullable error) {
        PPDispatchMain(^{
            [PPHUD dismiss];
            self.isAuthenticating = NO;
            [self setInteractionEnabled:YES];
            [self updateContinuePhoneButtonState];
            
            if (error) {
                [self notifySignInFailure:error];
                [PPAlertHelper showErrorIn:self
                                     title:kLang(@"auth_firebase_error_title")
                                  subtitle:[self pp_localizedAuthMessageForError:error
                                                                    fallbackKey:@"auth_error_message"]];
                return;
            }
            
            [self handleSuccessfulAuth:authResult method:PPSignInMethodGoogle];
        });
    }];
}


#pragma mark - Apple Sign-In Delegate

- (void)retryAppleSignInAfterMissingToken {
    self.appleSignInRetryCount += 1;
    if (self.appleSignInRetryCount > kPPAppleSignInMaxRetryCount) {
        self.isAuthenticating = NO;
        [self setInteractionEnabled:YES];
        [self updateContinuePhoneButtonState];
        NSError *appleTokenError = [NSError errorWithDomain:@"PPAuth"
                                                       code:1008
                                                   userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_apple_no_token")}];
        [self notifySignInFailure:appleTokenError];
        [PPAlertHelper showErrorIn:self
                             title:kLang(@"auth_apple_failed_title")
                          subtitle:kLang(@"auth_apple_no_token")];
        return;
    }
    
    PPDispatchMain(^{
        [PPHUD dismiss];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            self.isAuthenticating = NO;
            [self setInteractionEnabled:YES];
            [self updateContinuePhoneButtonState];
            [self startAppleSignInFlowResetRetry:NO];
        });
    });
}

- (void)authorizationController:(ASAuthorizationController *)controller didCompleteWithAuthorization:(ASAuthorization *)authorization API_AVAILABLE(ios(13.0)) {
    if ([authorization.credential isKindOfClass:[ASAuthorizationAppleIDCredential class]]) {
        ASAuthorizationAppleIDCredential *appleIDCredential = (ASAuthorizationAppleIDCredential *)authorization.credential;
        NSData *identityToken = appleIDCredential.identityToken;
        if (identityToken.length == 0) {
            [self retryAppleSignInAfterMissingToken];
            return;
        }
        NSString *idToken = [[NSString alloc] initWithData:identityToken encoding:NSUTF8StringEncoding];
        
        if (!idToken || self.currentNonce.length == 0) {
            [self retryAppleSignInAfterMissingToken];
            return;
        }
        
        FIROAuthCredential *credential = [FIROAuthProvider appleCredentialWithIDToken:idToken
                                                                             rawNonce:self.currentNonce
                                                                             fullName:appleIDCredential.fullName];
        
        [PPHUD showIndeterminateIn:self.view
                              title:kLang(@"auth_apple_signing_in")
                           subtitle:nil];

        [[FIRAuth auth] signInWithCredential:credential completion:^(FIRAuthDataResult * _Nullable authResult, NSError * _Nullable error) {
            PPDispatchMain(^{
                [PPHUD dismiss];
                self.isAuthenticating = NO;
                [self setInteractionEnabled:YES];
                [self updateContinuePhoneButtonState];
                
                if (error) {
                    [self notifySignInFailure:error];
                    [PPAlertHelper showErrorIn:self
                                         title:kLang(@"auth_apple_failed_title")
                                      subtitle:[self pp_localizedAuthMessageForError:error
                                                                        fallbackKey:@"auth_apple_no_token"]];
                    return;
                }
                
                self.appleSignInRetryCount = 0;
                [self handleSuccessfulAuth:authResult method:PPSignInMethodApple];
            });
        }];
    }
}

- (void)authorizationController:(ASAuthorizationController *)controller didCompleteWithError:(NSError *)error API_AVAILABLE(ios(13.0)) {
    PPDispatchMain(^{
        self.isAuthenticating = NO;
        [self setInteractionEnabled:YES];
        [self updateContinuePhoneButtonState];
        [PPHUD dismiss];
        [self notifySignInFailure:error];
        [PPAlertHelper showWarningIn:self
                             title:kLang(@"auth_apple_failed_title")
                          subtitle:[self pp_localizedAuthMessageForError:error
                                                              fallbackKey:@"auth_apple_no_token"]];
    });
}

- (ASPresentationAnchor)presentationAnchorForAuthorizationController:(ASAuthorizationController *)controller API_AVAILABLE(ios(13.0)) {
    return self.view.window;
}

#pragma mark - Post-Auth Handling

- (void)pp_switchToMainRootAfterSuccessfulAuthWithContext:(NSString *)context {
    PPDispatchMain(^{
        [self.view endEditing:YES];

        FIRUser *currentUser = [FIRAuth auth].currentUser;
        if (currentUser.uid.length == 0) {
            PPAuthDebugLog(@"[Auth] Root switch blocked after %@ because Firebase currentUser is missing.",
                           context ?: @"sign-in");
            return;
        }

        void (^performRootSwitch)(void) = ^{
            UIWindow *window = self.view.window ?: UIApplication.sharedApplication.keyWindow;
            if (!window) {
                PPAuthDebugLog(@"[Auth] Root switch fallback after %@ because active window is missing. currentUID=%@",
                               context ?: @"sign-in",
                               [self pp_safeAuthUIDForLog:[FIRAuth auth].currentUser]);
                [PPFunc reloadAppUI];
                return;
            }

            PPAuthDebugLog(@"[Auth] Root switch started after %@. currentUID=%@ windowRoot=%@ navDepth=%lu",
                           context ?: @"sign-in",
                           [self pp_safeAuthUIDForLog:currentUser],
                           NSStringFromClass(window.rootViewController.class),
                           (unsigned long)self.navigationController.viewControllers.count);

            PPRootTabBarController *rootVC = [[PPRootTabBarController alloc] init];
            rootVC.view.semanticContentAttribute = GM.setSemantic;
            window.semanticContentAttribute = GM.setSemantic;

            [UIView transitionWithView:window
                              duration:0.42
                               options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowAnimatedContent
                            animations:^{
                BOOL previousAnimationState = [UIView areAnimationsEnabled];
                [UIView setAnimationsEnabled:NO];
                window.rootViewController = rootVC;
                [window makeKeyAndVisible];
                [window layoutIfNeeded];
                [UIView setAnimationsEnabled:previousAnimationState];
            } completion:^(__unused BOOL finished) {
                PPAuthDebugLog(@"[Auth] Root switch completed after %@. currentUID=%@ newRoot=%@",
                               context ?: @"sign-in",
                               [self pp_safeAuthUIDForLog:[FIRAuth auth].currentUser],
                               NSStringFromClass(window.rootViewController.class));
            }];
        };

        UIViewController *presentingOwner = self.presentingViewController ?: self.navigationController.presentingViewController;
        if (self.presentedViewController) {
            [self dismissViewControllerAnimated:NO completion:^{
                if (presentingOwner) {
                    [presentingOwner dismissViewControllerAnimated:NO completion:performRootSwitch];
                } else {
                    performRootSwitch();
                }
            }];
        } else if (presentingOwner) {
            [presentingOwner dismissViewControllerAnimated:NO completion:performRootSwitch];
        } else {
            performRootSwitch();
        }
    });
}

- (void)pp_completeSuccessfulSignInWithUser:(UserModel *)userModel context:(NSString *)context {
    PPDispatchMain(^{
        PPAuthDebugLog(@"[Auth] Completing %@. firebaseUID=%@ modelID=%@ autoDismiss=%@ presented=%@",
                       context ?: @"sign-in",
                       [self pp_safeAuthUIDForLog:[FIRAuth auth].currentUser],
                       userModel.ID ?: @"<none>",
                       self.shouldAutoDismissOnSuccess ? @"YES" : @"NO",
                       NSStringFromClass(self.presentedViewController.class));

        if (self.signInSuccess) {
            self.signInSuccess(userModel);
        }

        if (self.shouldAutoDismissOnSuccess) {
            [self pp_switchToMainRootAfterSuccessfulAuthWithContext:context];
        }
    });
}

- (void)handleSuccessfulAuth:(FIRAuthDataResult *)authResult method:(PPSignInMethod)method {
    self.verificationID = nil;
    PPAuthDebugLog(@"[Auth] Successful %@ sign-in. resultUID=%@ currentUID=%@",
                   [self stringFromSignInMethod:method],
                   [self pp_safeAuthUIDForLog:authResult.user],
                   [self pp_safeAuthUIDForLog:[FIRAuth auth].currentUser]);
    [self.view endEditing:YES];
    
    [PPHUD showLoading:kLang(@"auth_setting_up_account")];

    [self fetchOrCreateUserModelWithAuthResult:authResult completion:^(UserModel *userModel, NSError *error) {
        [PPHUD dismiss];
        
        if (error) {
            PPAuthDebugLog(@"[Auth] User-model resolution failed | domain=%@ code=%ld", error.domain ?: @"", (long)error.code);
            [self notifySignInFailure:error];
            [PPAlertHelper showErrorIn:self
                                 title:kLang(@"auth_error_title")
                              subtitle:[self pp_localizedAuthMessageForError:error
                                                                 fallbackKey:@"auth_error_message"]];
            return;
        }
        
        [PPHUD showSuccess:kLang(@"auth_signin_success_title")];

        // ----------------------------------------------------
        // STEP 1 — Check if user needs to complete profile
        // ----------------------------------------------------

        BOOL needsProfile =
        (
            userModel.UserName.length == 0 ||
            userModel.UserName.length < 3 ||
            [userModel.UserName hasPrefix:@"user"] ||     // auto-generated → ask user to customize
            userModel.MobileNo.length == 0 ||
            userModel.UserEmail.length == 0
        );

        PPAuthDebugLog(@"[Auth] User-model resolution succeeded | hasModelID=%d needsProfile=%d",
                       userModel.ID.length > 0, needsProfile);

        // ----------------------------------------------------
        // STEP 2 — If incomplete → show PPCompleteProfileVC
        // ----------------------------------------------------

        if (needsProfile) {
            PPCompleteProfileVC *vc = [[PPCompleteProfileVC alloc] initWithUser:userModel];

            vc.onProfileCompleted = ^(UserModel *userModel) {
                PPAuthDebugLog(@"[Auth] Profile completion callback received");
                [self pp_completeSuccessfulSignInWithUser:userModel context:@"profile-complete"];
            };

            vc.modalPresentationStyle = UIModalPresentationFullScreen;

            UINavigationController *targetNav = self.navigationController;
            if (!targetNav && [self.presentedViewController isKindOfClass:[UINavigationController class]]) {
                targetNav = (UINavigationController *)self.presentedViewController;
            }

            PPAuthDebugLog(@"[Auth] Routing profile completion | hasTargetNav=%d", targetNav != nil);

            if (targetNav) {
                NSMutableArray<UIViewController *> *vcs = [targetNav.viewControllers mutableCopy];
                NSUInteger verificationIdx = NSNotFound;
                for (NSUInteger i = 0; i < vcs.count; i++) {
                    if ([vcs[i] isKindOfClass:[PPVerificationCodeViewController class]]) {
                        verificationIdx = i;
                        break;
                    }
                }
                if (verificationIdx != NSNotFound) {
                    PPAuthDebugLog(@"[Auth] Replacing verification controller with profile completion | index=%lu", (unsigned long)verificationIdx);
                    [vcs replaceObjectAtIndex:verificationIdx withObject:vc];
                    [targetNav setViewControllers:vcs animated:YES];
                } else {
                    PPAuthDebugLog(@"[Auth] Pushing profile completion controller");
                    [targetNav pushViewController:vc animated:YES];
                }
            } else {
                PPAuthDebugLog(@"[Auth] Presenting profile completion controller modally");
                UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
                nav.navigationBarHidden = NO;
                nav.modalPresentationStyle = UIModalPresentationFullScreen;
                [self presentViewController:nav animated:YES completion:nil];
            }
            return; // stop flow here
        }

        // ----------------------------------------------------
        // STEP 3 — Profile is complete, continue as normal
        // ----------------------------------------------------

        NSLog(@"[PPVerticationOTP] [PPUserSigningController] Profile complete -> Proceeding to main root switch");
        [self pp_completeSuccessfulSignInWithUser:userModel context:[self stringFromSignInMethod:method]];
    }];
}

- (void)completeUserFetchWithUser:(UserModel *)user
                            error:(NSError *)error
                       completion:(void(^)(UserModel *user, NSError *error))completion {
    if (!completion) {
        return;
    }
    PPDispatchMain(^{
        completion(user, error);
    });
}

- (void)fetchOrCreateUserModelWithAuthResult:(FIRAuthDataResult *)authResult
                                  completion:(void(^)(UserModel *user, NSError *error))completion {
    FIRUser *authUser = authResult.user;
    if (!authUser.uid.length) {
        NSError *missingAuthError = [NSError errorWithDomain:@"PPAuth"
                                                         code:401
                                                     userInfo:@{NSLocalizedDescriptionKey: kLang(@"error_missing_authenticated_user")}];
        [self completeUserFetchWithUser:nil error:missingAuthError completion:completion];
        return;
    }

    BOOL isNewUser = authResult.additionalUserInfo.isNewUser;
    if (isNewUser && !self.shouldCreateUserDocument) {
        NSError *createDisabledError = [NSError errorWithDomain:@"PPAuth"
                                                           code:403
                                                       userInfo:@{NSLocalizedDescriptionKey: kLang(@"error_user_creation_is_disabled")}];
        [self completeUserFetchWithUser:nil error:createDisabledError completion:completion];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [UsrMgr handlePostSignInForAuthResult:authResult
                                isNewUser:isNewUser
                                completion:^(UserModel * _Nullable syncedUser, NSError * _Nullable syncError) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        if (syncError && !syncedUser) {
            [self completeUserFetchWithUser:nil error:syncError completion:completion];
            return;
        }

        BOOL isBlockedAccountError =
            syncError &&
            [syncError.domain isEqualToString:FUErrorDomain] &&
            syncError.code == FUErrorCodePermissionDenied;
        if (isBlockedAccountError) {
            [self completeUserFetchWithUser:nil error:syncError completion:completion];
            return;
        }

        UserModel *resolvedUser = syncedUser ?: UsrMgr.currentUser;
        if (resolvedUser) {
            NSString *storedPhone = resolvedUser.MobileNo.length > 0 ? resolvedUser.MobileNo : authUser.phoneNumber;
            [self pp_persistPhoneCountryFromMobileNumber:storedPhone];
        }
        if (!resolvedUser) {
            [UsrMgr reloadCurrentUserWithCompletion:^(UserModel * _Nullable user, NSError * _Nullable reloadError) {
                [self completeUserFetchWithUser:user error:reloadError completion:completion];
            }];
            return;
        }

        // Bootstrap country/mobile metadata once for fresh accounts when we can infer safe values.
        NSMutableDictionary<NSString *, id> *bootstrapUpdates = [NSMutableDictionary dictionary];
        CountryCodeModel *bootstrapCountry = self.autoDetectedCountry;
        if (bootstrapCountry.ID <= 0) {
            NSString *currentCountryISO = PPSafeString(CitiesManager.shared.CurrentCountry.iso);
            if (currentCountryISO.length > 0) {
                NSArray<CountryCodeModel *> *countries =
                    [GM getMiddleEastCountriesForLanguage:[Language currentLanguageCode]];
                bootstrapCountry = [self pp_countryWithISOCode:currentCountryISO inCountries:countries];
            }
        }

        NSString *existingMobile = [PPSafeString(resolvedUser.MobileNo)
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

        if (isNewUser && bootstrapCountry.ID > 0) {
            bootstrapUpdates[@"CountryID"] = @(bootstrapCountry.ID);
        }
        NSString *countryName = [PPSafeString(bootstrapCountry.country)
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (isNewUser && countryName.length > 0) {
            bootstrapUpdates[@"CountryName"] = countryName;
        }

        NSString *normalizedDialCode = [self normalizedCountryCode:bootstrapCountry.phoneCode];
        if (isNewUser && normalizedDialCode.length > 0) {
            bootstrapUpdates[@"CountryDialCode"] = normalizedDialCode;
        }

        NSString *isoCode = [[PPSafeString(bootstrapCountry.isoCountryCode)
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] uppercaseString];
        if (isNewUser && isoCode.length == 2) {
            bootstrapUpdates[@"CountryIsoCode"] = isoCode;
        }

        NSString *phoneDialCode = [self normalizedCountryCode:self.currentPhoneCode];
        if (phoneDialCode.length == 0) {
            phoneDialCode = normalizedDialCode;
        }
        NSString *candidateMobile = @"";
        if (self.normalizedPhoneDigits.length > 0 && phoneDialCode.length > 0) {
            candidateMobile = [NSString stringWithFormat:@"%@%@",
                               phoneDialCode,
                               self.normalizedPhoneDigits];
        }
        if (existingMobile.length == 0 && candidateMobile.length > 0) {
            bootstrapUpdates[@"MobileNo"] = candidateMobile;
        }

        if (bootstrapUpdates.count > 0) {
            [UsrMgr updateCurrentUserProfileWithValues:bootstrapUpdates completion:^(NSError * _Nullable updateError) {
                if (updateError) {
                    NSLog(@"[Auth] Bootstrap user metadata update failed: %@", updateError.localizedDescription);
                }
                [UsrMgr reloadCurrentUserWithCompletion:^(UserModel * _Nullable refreshedUser, NSError * _Nullable reloadError) {
                    UserModel *finalUser = refreshedUser ?: resolvedUser;
                    NSError *finalError = finalUser ? nil : (syncError ?: updateError ?: reloadError);
                    [self completeUserFetchWithUser:finalUser error:finalError completion:completion];
                }];
            }];
            return;
        }

        [self completeUserFetchWithUser:resolvedUser error:nil completion:completion];
    }];
}

#pragma mark - Username Generator (Enhanced)

- (void)generateSmartUsernameForUser:(UserModel *)userModel
                           authUser:(FIRUser *)user
                          completion:(void(^)(NSString *username))completion {

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        
        NSString *base = @"";
        
        // 1. Phone login → use last 3–4 digits
        if (user.phoneNumber.length >= 4) {
            NSString *last = [user.phoneNumber substringFromIndex:user.phoneNumber.length - 4];
            base = [NSString stringWithFormat:@"user%@", last];
        }
        // 2. Email login → use prefix
        else if (user.email.length > 0) {
            NSString *rawPrefix = [[user.email componentsSeparatedByString:@"@"] firstObject] ?: @"";
            NSRange fullRange = NSMakeRange(0, rawPrefix.length);

            NSString *emailPrefix = [rawPrefix stringByReplacingOccurrencesOfString:@"[^a-zA-Z0-9]"
                                                                         withString:@""
                                                                            options:NSRegularExpressionSearch
                                                                              range:fullRange];

            base = [NSString stringWithFormat:@"user%@", emailPrefix.lowercaseString];
        }
        // 3. Random pet word + number
        else {
            NSArray *petWords = @[ @"paws", @"whisker", @"furball", @"puppy", @"kitty", @"pawprint" ];
            NSString *word = petWords[arc4random_uniform((uint32_t)petWords.count)];
            base = [NSString stringWithFormat:@"%@%d", word, arc4random_uniform(999)];
        }

        // 4. Remove profanity / special chars / spaces
        base = [self sanitizeUsername:base];

        completion(base);
    });
}

- (NSString *)sanitizeUsername:(NSString *)input {

    // Remove special chars
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"];
    NSMutableString *filtered = [NSMutableString string];

    for (int i = 0; i < input.length; i++) {
        unichar c = [input characterAtIndex:i];
        if ([allowed characterIsMember:c]) {
            [filtered appendFormat:@"%c", c];
        }
    }

    NSString *clean = filtered.lowercaseString;

    // Profanity filter
    NSArray *badWords = @[ @"fuck", @"shit", @"bitch", @"ass", @"sex", @"dick" ];
    for (NSString *bad in badWords) {
        if ([clean containsString:bad]) {
            clean = [clean stringByReplacingOccurrencesOfString:bad withString:@"user"];
        }
    }

    // Trim long usernames
    if (clean.length > 20) {
        clean = [clean substringToIndex:20];
    }

    return clean;
}

- (void)ensureUniqueUsername:(NSString *)base completion:(void(^)(NSString *unique))completion {
    NSString *normalizedBase = [self sanitizeUsername:base ?: @""];
    if (normalizedBase.length == 0) {
        normalizedBase = [NSString stringWithFormat:@"user%u", arc4random_uniform(10000)];
    }
    
    FIRCollectionReference *users = [[FIRFirestore firestore] collectionWithPath:kPPUsersCollection];
    [self checkUsernameCandidateWithBase:normalizedBase
                                  suffix:0
                                   users:users
                              completion:completion];
}

- (void)checkUsernameCandidateWithBase:(NSString *)normalizedBase
                                suffix:(NSInteger)suffix
                                 users:(FIRCollectionReference *)users
                            completion:(void(^)(NSString *unique))completion {
    NSString *candidate = suffix == 0
    ? normalizedBase
    : [NSString stringWithFormat:@"%@%ld", normalizedBase, (long)suffix];
    
    [[users queryWhereField:kPPFirestoreUserNameField isEqualTo:candidate]
     getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            NSString *fallback = [NSString stringWithFormat:@"%@%u", normalizedBase, arc4random_uniform(10000)];
            completion(fallback);
            return;
        }
        
        if (snapshot.documents.count == 0) {
            completion(candidate);
            return;
        }
        
        [self checkUsernameCandidateWithBase:normalizedBase
                                      suffix:suffix + 1
                                       users:users
                                  completion:completion];
    }];
}

#pragma mark - Utility Methods

- (void)pp_animateEntranceIfNeeded {
    if (self.didAnimateEntrance) return;
    self.didAnimateEntrance = YES;

    [PPAuthScaffoldView animateEntranceForViews:@[
        self.headerStack,
        self.phoneSectionCard,
        self.separatorView,
        self.socialSectionCard
    ] inContainer:self.view];
}

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    if (textField == self.phoneNumberField) {
        [self refreshPhoneLiveState];
    }
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    if (textField == self.phoneNumberField) [self refreshPhoneLiveState];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField == self.phoneNumberField) {
        [textField resignFirstResponder];
        [self handlePhoneSignIn];
        return NO;
    }
    return YES;
}

- (void)pp_addPressAnimationToButton:(UIButton *)button {
    if (!button) {
        return;
    }
    [button addTarget:self action:@selector(pp_pressDown:) forControlEvents:UIControlEventTouchDown];
    [button addTarget:self action:@selector(pp_pressUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
}

- (void)pp_pressDown:(UIButton *)button {
    [UIView animateWithDuration:0.08
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        button.transform = CGAffineTransformMakeScale(0.965, 0.965);
        button.layer.shadowOpacity = MAX(button.layer.shadowOpacity * 0.7, 0.04);
    } completion:nil];
}

- (void)pp_pressUp:(UIButton *)button {
    [UIView animateWithDuration:0.22
                          delay:0.0
         usingSpringWithDamping:0.78
          initialSpringVelocity:0.45
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        button.transform = CGAffineTransformIdentity;
        if (button == self.googleSignInButton) {
            button.layer.shadowOpacity = 0.08;
        } else if (button == self.appleSignInButton) {
            button.layer.shadowOpacity = 0.10;
        } else {
            button.layer.shadowOpacity = 0.0;
        }
    } completion:nil];
}

- (void)notifySignInFailure:(NSError *)error {
    if (!error || !self.signInFailure) {
        return;
    }
    self.signInFailure(error);
}

- (void)setInteractionEnabled:(BOOL)enabled {
    self.appleSignInButton.enabled = enabled;
    self.googleSignInButton.enabled = enabled;
    self.phoneNumberField.enabled = enabled;
    self.countryCodePickerBtn.enabled = enabled;
    self.countryCodePickerBtn.userInteractionEnabled = enabled;
    self.closeButton.enabled = enabled;
    self.otherMethodsButton.enabled = enabled;
    
    CGFloat alpha = enabled ? 1.0 : 0.6;
    self.appleSignInButton.alpha = alpha;
    self.googleSignInButton.alpha = alpha;
    self.closeButton.alpha = alpha;
    
    if (!enabled) {
        self.continuePhoneButton.enabled = NO;
        self.continuePhoneButton.alpha = 0.6;
    } else {
        [self updateContinuePhoneButtonState];
    }
}

- (NSString *)stringFromSignInMethod:(PPSignInMethod)method {
    switch (method) {
        case PPSignInMethodPhone: return @"Phone";
        case PPSignInMethodApple: return @"Apple";
        case PPSignInMethodGoogle: return @"Google";
        default: return @"Unknown";
    }
}

#pragma mark - Security Utilities

- (NSString *)randomNonce:(NSInteger)length {
    if (length <= 0) {
        return @"";
    }
    NSString *characterSet = @"0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._";
    NSMutableString *result = [NSMutableString stringWithCapacity:length];
    
    while (result.length < length) {
        uint8_t random = 0;
        int status = SecRandomCopyBytes(kSecRandomDefault, 1, &random);
        if (status != errSecSuccess) {
            random = (uint8_t)arc4random_uniform((uint32_t)characterSet.length);
        }
        if (random < characterSet.length) {
            unichar character = [characterSet characterAtIndex:random];
            [result appendFormat:@"%C", character];
        }
    }
    
    return result;
}

- (NSString *)stringBySha256HashingString:(NSString *)input {
    const char *string = [input UTF8String];
    unsigned char result[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(string, (CC_LONG)strlen(string), result);
    
    NSMutableString *hashed = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hashed appendFormat:@"%02x", result[i]];
    }
    return hashed;
}

@end
