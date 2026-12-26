//
//  PPFormEngine.m
//
//  Reusable UIKit form engine + pixel-perfect row UI.
//  No third-party dependencies.
//

#import "PPFormEngine.h"

static CGFloat PPFormPixel(void) {
    return 1.0 / UIScreen.mainScreen.scale;
}

static NSString * const PPFormEngineMissingLocalizationSentinel = @"__PP_MISSING__";

static NSString *PPFormEngineLocalizedString(NSString *key, NSString *fallback) {
    if (key.length == 0) return fallback ?: @"";
    NSString *value = [Language get:key alter:PPFormEngineMissingLocalizationSentinel];
    if (![value isKindOfClass:NSString.class] || value.length == 0 || [value isEqualToString:PPFormEngineMissingLocalizationSentinel]) {
        return fallback ?: @"";
    }
    return value;
}

static UISemanticContentAttribute PPFormEngineSemanticAttribute(void) {
    return Language.isRTL ? UISemanticContentAttributeForceRightToLeft : UISemanticContentAttributeForceLeftToRight;
}

static NSTextAlignment PPFormEngineTextAlignment(void) {
    return Language.isRTL ? NSTextAlignmentRight : NSTextAlignmentLeft;
}

@implementation PPFormStyle

+ (instancetype)defaultStyle {
    PPFormStyle *style = [[PPFormStyle alloc] init];

    style.cardBackgroundColor = UIColor.whiteColor;
    style.fieldBackgroundColor = [[UIColor colorWithWhite:0.96 alpha:1.0] colorWithAlphaComponent:0.42];
    style.accentColor = UIColor.systemTealColor;
    style.primaryTextColor = [UIColor colorWithWhite:0.08 alpha:1.0];
    style.secondaryTextColor = [UIColor colorWithWhite:0.43 alpha:1.0];
    style.errorColor = UIColor.systemRedColor;
    style.cardBorderColor = [[UIColor colorWithWhite:0.43 alpha:1.0] colorWithAlphaComponent:0.075];
    style.fieldBorderColor = [UIColor.systemTealColor colorWithAlphaComponent:0.09];
    style.shadowColor = UIColor.blackColor;

    style.titleFont = [UIFont systemFontOfSize:11.5 weight:UIFontWeightBold];
    style.inputFont = [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
    style.placeholderFont = [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
    style.errorFont = [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium];
    style.attachmentTitleFont = [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
    style.attachmentSubtitleFont = [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium];

    style.stackSpacing = 12.0;
    style.cardCornerRadius = 20.0;
    style.fieldCornerRadius = 16.0;
    style.attachmentThumbCornerRadius = 14.0;
    style.cardBorderWidth = PPFormPixel();
    style.fieldBorderWidth = PPFormPixel();
    style.shadowOpacity = 0.035;
    style.shadowRadius = 18.0;
    style.shadowOffset = CGSizeMake(0.0, 8.0);

    style.accentLeading = 14.0;
    style.accentTop = 16.0;
    style.accentWidth = 3.0;
    style.accentHeight = 22.0;
    style.titleLeadingFromAccent = 9.0;
    style.titleTrailing = 14.0;
    style.titleToFieldSpacing = 10.0;

    style.fieldLeading = 12.0;
    style.fieldTrailing = 12.0;
    style.fieldTopInset = 11.0;
    style.fieldHorizontalInset = 12.0;
    style.fieldBottomInset = 11.0;

    style.rowBottomInset = 12.0;
    style.errorTopSpacing = 6.0;
    style.attachmentDividerTopSpacing = 10.0;
    style.attachmentZoneTopSpacing = 8.0;
    style.attachmentZoneBottomInset = 10.0;

    style.minimumSingleLineFieldHeight = 46.0;
    style.minimumTextViewFieldHeight = 116.0;
    style.attachmentThumbSize = 44.0;
    style.groupedMode = NO;
    style.hideAccentStrip = NO;
    style.layoutAxis = UILayoutConstraintAxisVertical;

    return style;
}

- (id)copyWithZone:(NSZone *)zone {
    PPFormStyle *copy = [[[self class] allocWithZone:zone] init];
    copy.cardBackgroundColor = self.cardBackgroundColor;
    copy.fieldBackgroundColor = self.fieldBackgroundColor;
    copy.accentColor = self.accentColor;
    copy.primaryTextColor = self.primaryTextColor;
    copy.secondaryTextColor = self.secondaryTextColor;
    copy.errorColor = self.errorColor;
    copy.cardBorderColor = self.cardBorderColor;
    copy.fieldBorderColor = self.fieldBorderColor;
    copy.shadowColor = self.shadowColor;

    copy.titleFont = self.titleFont;
    copy.inputFont = self.inputFont;
    copy.placeholderFont = self.placeholderFont;
    copy.errorFont = self.errorFont;
    copy.attachmentTitleFont = self.attachmentTitleFont;
    copy.attachmentSubtitleFont = self.attachmentSubtitleFont;

    copy.stackSpacing = self.stackSpacing;
    copy.cardCornerRadius = self.cardCornerRadius;
    copy.fieldCornerRadius = self.fieldCornerRadius;
    copy.attachmentThumbCornerRadius = self.attachmentThumbCornerRadius;
    copy.cardBorderWidth = self.cardBorderWidth;
    copy.fieldBorderWidth = self.fieldBorderWidth;
    copy.shadowOpacity = self.shadowOpacity;
    copy.shadowRadius = self.shadowRadius;
    copy.shadowOffset = self.shadowOffset;

    copy.groupedMode = self.groupedMode;
    copy.hideAccentStrip = self.hideAccentStrip;
    copy.layoutAxis = self.layoutAxis;

    copy.accentLeading = self.accentLeading;
    copy.accentTop = self.accentTop;
    copy.accentWidth = self.accentWidth;
    copy.accentHeight = self.accentHeight;
    copy.titleLeadingFromAccent = self.titleLeadingFromAccent;
    copy.titleTrailing = self.titleTrailing;
    copy.titleToFieldSpacing = self.titleToFieldSpacing;

    copy.fieldLeading = self.fieldLeading;
    copy.fieldTrailing = self.fieldTrailing;
    copy.fieldTopInset = self.fieldTopInset;
    copy.fieldHorizontalInset = self.fieldHorizontalInset;
    copy.fieldBottomInset = self.fieldBottomInset;

    copy.rowBottomInset = self.rowBottomInset;
    copy.errorTopSpacing = self.errorTopSpacing;
    copy.attachmentDividerTopSpacing = self.attachmentDividerTopSpacing;
    copy.attachmentZoneTopSpacing = self.attachmentZoneTopSpacing;
    copy.attachmentZoneBottomInset = self.attachmentZoneBottomInset;

    copy.minimumSingleLineFieldHeight = self.minimumSingleLineFieldHeight;
    copy.minimumTextViewFieldHeight = self.minimumTextViewFieldHeight;
    copy.attachmentThumbSize = self.attachmentThumbSize;
    return copy;
}

@end

@implementation PPFormFieldConfig

+ (instancetype)fieldWithIdentifier:(NSString *)identifier
                              title:(NSString *)title
                        placeholder:(NSString *)placeholder
                          inputType:(PPFormInputType)inputType {
    PPFormFieldConfig *config = [[PPFormFieldConfig alloc] init];
    config.identifier = identifier ?: @"";
    config.title = title ?: @"";
    config.placeholder = placeholder ?: @"";
    config.inputType = inputType;
    config.keyboardType = UIKeyboardTypeDefault;
    config.value = @"";
    config.required = NO;
    config.enabled = YES;
    config.hidden = NO;
    config.attachmentTitle = PPFormEngineLocalizedString(@"form_attachment_add_title", @"Attach document");
    config.attachmentSubtitle = PPFormEngineLocalizedString(@"form_attachment_add_subtitle", @"Upload from camera, photos, scan, or files");
    config.attachmentLoading = NO;
    config.attachmentRemoveHidden = YES;

    if (inputType == PPFormInputTypePhone) {
        config.keyboardType = UIKeyboardTypePhonePad;
    } else if (inputType == PPFormInputTypeNumber) {
        config.keyboardType = UIKeyboardTypeNumberPad;
    }

    return config;
}

- (id)copyWithZone:(NSZone *)zone {
    PPFormFieldConfig *copy = [[[self class] allocWithZone:zone] init];
    copy.identifier = self.identifier;
    copy.title = self.title;
    copy.placeholder = self.placeholder;
    copy.inputType = self.inputType;
    copy.keyboardType = self.keyboardType;
    copy.value = self.value;
    copy.required = self.required;
    copy.enabled = self.enabled;
    copy.hidden = self.hidden;
    copy.attachmentTitle = self.attachmentTitle;
    copy.attachmentSubtitle = self.attachmentSubtitle;
    copy.attachmentImage = self.attachmentImage;
    copy.attachmentLoading = self.attachmentLoading;
    copy.attachmentRemoveHidden = self.attachmentRemoveHidden;
    copy.validationBlock = self.validationBlock;
    copy.textChangeBlock = self.textChangeBlock;
    copy.pickerTapBlock = self.pickerTapBlock;
    copy.attachmentTapBlock = self.attachmentTapBlock;
    copy.attachmentRemoveBlock = self.attachmentRemoveBlock;
    return copy;
}

@end

@interface PPFormFieldRowView ()
@property (nonatomic, assign, readwrite) PPFormInputType inputType;
@property (nonatomic, strong, readwrite) UILabel *titleLabel;
@property (nonatomic, strong, readwrite, nullable) UITextField *textField;
@property (nonatomic, strong, readwrite, nullable) UITextView *textView;
@property (nonatomic, strong, readwrite, nullable) UIButton *pickerButton;
@property (nonatomic, strong, readwrite, nullable) UIStackView *attachmentZone;
@property (nonatomic, strong, readwrite, nullable) UIImageView *attachmentImageView;
@property (nonatomic, strong, readwrite, nullable) UILabel *attachmentTitleLabel;
@property (nonatomic, strong, readwrite, nullable) UILabel *attachmentSubtitleLabel;
@property (nonatomic, strong, readwrite, nullable) UIActivityIndicatorView *attachmentActivityView;
@property (nonatomic, strong, readwrite, nullable) UIButton *attachmentRemoveButton;

@property (nonatomic, strong) PPFormStyle *style;
@property (nonatomic, strong) UIView *cardView;
@property (nonatomic, strong) UIView *fieldSurface;
@property (nonatomic, strong) UILabel *errorLabel;
@property (nonatomic, strong) UIImageView *pickerIconView;
@property (nonatomic, strong) UILabel *textViewPlaceholderLabel;
@property (nonatomic, strong) PPFormFieldConfig *config;
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) BOOL isEditingField;
@end

@implementation PPFormFieldRowView

@synthesize enabled = _enabled;

- (instancetype)initWithConfig:(PPFormFieldConfig *)config style:(PPFormStyle *)style {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _config = [config copy];
        _inputType = config.inputType;
        _style = [style ?: [PPFormStyle defaultStyle] copy];

        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.semanticContentAttribute = PPFormEngineSemanticAttribute();

        [self pp_build];
        [self applyConfig:config];
    }
    return self;
}

- (void)pp_build {
    self.cardView = [[UIView alloc] init];
    self.cardView.translatesAutoresizingMaskIntoConstraints = NO;
    self.cardView.semanticContentAttribute = PPFormEngineSemanticAttribute();

    if (self.style.groupedMode) {
        self.cardView.backgroundColor = UIColor.clearColor;
        self.cardView.layer.borderWidth = 0.0;
        self.cardView.layer.shadowOpacity = 0.0;
    } else {
        self.cardView.backgroundColor = self.style.cardBackgroundColor;
        self.cardView.layer.cornerRadius = self.style.cardCornerRadius;
        if (@available(iOS 13.0, *)) self.cardView.layer.cornerCurve = kCACornerCurveContinuous;
        self.cardView.layer.borderWidth = self.style.cardBorderWidth;
        self.cardView.layer.shadowOffset = self.style.shadowOffset;
        self.cardView.layer.shadowRadius = self.style.shadowRadius;
        self.cardView.layer.shadowOpacity = self.style.shadowOpacity;
    }
    [self addSubview:self.cardView];

    BOOL hideAccent = self.style.hideAccentStrip || self.style.groupedMode || self.style.accentWidth <= 0.0;

    UIView *accentView = nil;
    if (!hideAccent) {
        accentView = [[UIView alloc] init];
        accentView.translatesAutoresizingMaskIntoConstraints = NO;
        accentView.backgroundColor = [self.style.accentColor colorWithAlphaComponent:0.72];
        accentView.layer.cornerRadius = 1.5;
        if (@available(iOS 13.0, *)) accentView.layer.cornerCurve = kCACornerCurveContinuous;
        [self.cardView addSubview:accentView];
    }

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.titleLabel.font = self.style.titleFont;
    self.titleLabel.textColor = self.style.groupedMode ? [self.style.secondaryTextColor colorWithAlphaComponent:0.92] : [self.style.primaryTextColor colorWithAlphaComponent:0.82];
    self.titleLabel.semanticContentAttribute = PPFormEngineSemanticAttribute();
    self.titleLabel.textAlignment = PPFormEngineTextAlignment();
    self.titleLabel.numberOfLines = 1;
    self.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.titleLabel.minimumScaleFactor = 0.88;
    [self.cardView addSubview:self.titleLabel];

    self.fieldSurface = [[UIView alloc] init];
    self.fieldSurface.translatesAutoresizingMaskIntoConstraints = NO;
    self.fieldSurface.semanticContentAttribute = PPFormEngineSemanticAttribute();
    self.fieldSurface.backgroundColor = self.style.fieldBackgroundColor;
    self.fieldSurface.layer.cornerRadius = self.style.fieldCornerRadius;
    if (@available(iOS 13.0, *)) self.fieldSurface.layer.cornerCurve = kCACornerCurveContinuous;
    self.fieldSurface.layer.borderWidth = self.style.fieldBorderWidth;
    [self.cardView addSubview:self.fieldSurface];

    UIView *inputView = [self pp_makeInputView];
    [self.fieldSurface addSubview:inputView];

    self.errorLabel = [[UILabel alloc] init];
    self.errorLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.errorLabel.font = self.style.errorFont;
    self.errorLabel.textColor = self.style.errorColor;
    self.errorLabel.semanticContentAttribute = PPFormEngineSemanticAttribute();
    self.errorLabel.textAlignment = PPFormEngineTextAlignment();
    self.errorLabel.numberOfLines = 2;
    self.errorLabel.hidden = YES;
    [self.cardView addSubview:self.errorLabel];

    CGFloat minimumFieldHeight = self.inputType == PPFormInputTypeTextView ? self.style.minimumTextViewFieldHeight : self.style.minimumSingleLineFieldHeight;

    NSMutableArray<NSLayoutConstraint *> *constraints = [NSMutableArray arrayWithArray:@[
        [self.cardView.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.cardView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [self.cardView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [self.cardView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
    ]];

    if (accentView) {
        NSLayoutConstraint *accentTopPreferred = [accentView.topAnchor constraintEqualToAnchor:self.cardView.topAnchor constant:self.style.accentTop];
        accentTopPreferred.priority = UILayoutPriorityDefaultHigh;
        [constraints addObjectsFromArray:@[
            [accentView.leadingAnchor constraintEqualToAnchor:self.cardView.leadingAnchor constant:self.style.accentLeading],
            [accentView.topAnchor constraintGreaterThanOrEqualToAnchor:self.cardView.topAnchor constant:self.style.accentTop],
            accentTopPreferred,
            [accentView.centerYAnchor constraintEqualToAnchor:self.titleLabel.centerYAnchor],
            [accentView.widthAnchor constraintEqualToConstant:self.style.accentWidth],
            [accentView.heightAnchor constraintEqualToConstant:self.style.accentHeight],

            [self.titleLabel.topAnchor constraintGreaterThanOrEqualToAnchor:self.cardView.topAnchor constant:self.style.accentTop],
            [self.titleLabel.leadingAnchor constraintEqualToAnchor:accentView.trailingAnchor constant:self.style.titleLeadingFromAccent],
            [self.titleLabel.trailingAnchor constraintEqualToAnchor:self.cardView.trailingAnchor constant:-self.style.titleTrailing],

            [self.fieldSurface.topAnchor constraintEqualToAnchor:self.titleLabel.bottomAnchor constant:self.style.titleToFieldSpacing],
            [self.fieldSurface.leadingAnchor constraintEqualToAnchor:self.cardView.leadingAnchor constant:self.style.fieldLeading],
            [self.fieldSurface.trailingAnchor constraintEqualToAnchor:self.cardView.trailingAnchor constant:-self.style.fieldTrailing],
            [self.fieldSurface.heightAnchor constraintGreaterThanOrEqualToConstant:minimumFieldHeight],
        ]];
    } else {
        CGFloat leadPad = self.style.fieldLeading;
        CGFloat trailPad = self.style.fieldTrailing;
        CGFloat topPad = self.style.groupedMode ? 4.0 : self.style.accentTop;
        CGFloat fieldSpacing = self.style.groupedMode ? 6.0 : self.style.titleToFieldSpacing;

        [constraints addObjectsFromArray:@[
            [self.titleLabel.topAnchor constraintEqualToAnchor:self.cardView.topAnchor constant:topPad],
            [self.titleLabel.leadingAnchor constraintEqualToAnchor:self.cardView.leadingAnchor constant:leadPad],
            [self.titleLabel.trailingAnchor constraintEqualToAnchor:self.cardView.trailingAnchor constant:-trailPad],

            [self.fieldSurface.topAnchor constraintEqualToAnchor:self.titleLabel.bottomAnchor constant:fieldSpacing],
            [self.fieldSurface.leadingAnchor constraintEqualToAnchor:self.cardView.leadingAnchor constant:leadPad],
            [self.fieldSurface.trailingAnchor constraintEqualToAnchor:self.cardView.trailingAnchor constant:-trailPad],
            [self.fieldSurface.heightAnchor constraintGreaterThanOrEqualToConstant:minimumFieldHeight],
        ]];
    }

    CGFloat inTop = self.style.fieldTopInset;
    CGFloat inBottom = self.style.fieldBottomInset;
    CGFloat inHoriz = self.style.fieldHorizontalInset;
    CGFloat trailingInset = inHoriz;
    if (self.inputType == PPFormInputTypePicker) {
        trailingInset = inHoriz + 24.0;
    }

    [constraints addObjectsFromArray:@[
        [inputView.topAnchor constraintEqualToAnchor:self.fieldSurface.topAnchor constant:inTop],
        [inputView.leadingAnchor constraintEqualToAnchor:self.fieldSurface.leadingAnchor constant:inHoriz],
        [inputView.trailingAnchor constraintEqualToAnchor:self.fieldSurface.trailingAnchor constant:-trailingInset],
        [inputView.bottomAnchor constraintEqualToAnchor:self.fieldSurface.bottomAnchor constant:-inBottom],

        [self.errorLabel.topAnchor constraintEqualToAnchor:self.fieldSurface.bottomAnchor constant:self.style.errorTopSpacing],
        [self.errorLabel.leadingAnchor constraintEqualToAnchor:self.fieldSurface.leadingAnchor],
        [self.errorLabel.trailingAnchor constraintEqualToAnchor:self.fieldSurface.trailingAnchor],
    ]];

    if (self.style.groupedMode && self.inputType != PPFormInputTypeAttachment) {
        [constraints addObject:[self.fieldSurface.bottomAnchor constraintEqualToAnchor:self.cardView.bottomAnchor constant:-self.style.rowBottomInset]];
    } else if (self.inputType != PPFormInputTypeAttachment) {
        [constraints addObject:[self.errorLabel.bottomAnchor constraintEqualToAnchor:self.cardView.bottomAnchor constant:-self.style.rowBottomInset]];
    }

    if (self.inputType == PPFormInputTypeAttachment) {
        UIView *divider = [[UIView alloc] init];
        divider.translatesAutoresizingMaskIntoConstraints = NO;
        divider.backgroundColor = [self.style.accentColor colorWithAlphaComponent:0.08];
        [self.cardView addSubview:divider];

        self.attachmentZone = [self pp_makeAttachmentZone];
        [self.cardView addSubview:self.attachmentZone];

        [constraints addObjectsFromArray:@[
            [divider.topAnchor constraintEqualToAnchor:self.errorLabel.bottomAnchor constant:self.style.attachmentDividerTopSpacing],
            [divider.leadingAnchor constraintEqualToAnchor:self.cardView.leadingAnchor constant:14.0],
            [divider.trailingAnchor constraintEqualToAnchor:self.cardView.trailingAnchor constant:-14.0],
            [divider.heightAnchor constraintEqualToConstant:PPFormPixel()],

            [self.attachmentZone.topAnchor constraintEqualToAnchor:divider.bottomAnchor constant:self.style.attachmentZoneTopSpacing],
            [self.attachmentZone.leadingAnchor constraintEqualToAnchor:self.cardView.leadingAnchor constant:14.0],
            [self.attachmentZone.trailingAnchor constraintEqualToAnchor:self.cardView.trailingAnchor constant:-14.0],
            [self.attachmentZone.bottomAnchor constraintEqualToAnchor:self.cardView.bottomAnchor constant:-self.style.attachmentZoneBottomInset],
        ]];
    }

    [NSLayoutConstraint activateConstraints:constraints];
    [self pp_refreshDynamicLayerColorsAnimated:NO];
}

- (UIView *)pp_makeInputView {
    if (self.inputType == PPFormInputTypeTextView) {
        self.textView = [[UITextView alloc] init];
        self.textView.translatesAutoresizingMaskIntoConstraints = NO;
        self.textView.backgroundColor = UIColor.clearColor;
        self.textView.textColor = self.style.primaryTextColor;
        self.textView.tintColor = self.style.accentColor;
        self.textView.font = self.style.inputFont;
        self.textView.semanticContentAttribute = PPFormEngineSemanticAttribute();
        self.textView.textAlignment = PPFormEngineTextAlignment();
        self.textView.textContainerInset = UIEdgeInsetsMake(10, 8, 10, 8);
        self.textView.textContainer.lineFragmentPadding = 0;
        self.textView.delegate = self;

        self.textViewPlaceholderLabel = [[UILabel alloc] init];
        self.textViewPlaceholderLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.textViewPlaceholderLabel.font = self.style.placeholderFont;
        self.textViewPlaceholderLabel.textColor = [self.style.secondaryTextColor colorWithAlphaComponent:0.72];
        self.textViewPlaceholderLabel.semanticContentAttribute = PPFormEngineSemanticAttribute();
        self.textViewPlaceholderLabel.textAlignment = PPFormEngineTextAlignment();
        self.textViewPlaceholderLabel.numberOfLines = 0;
        [self.textView addSubview:self.textViewPlaceholderLabel];
        [NSLayoutConstraint activateConstraints:@[
            [self.textViewPlaceholderLabel.topAnchor constraintEqualToAnchor:self.textView.topAnchor constant:10.0],
            [self.textViewPlaceholderLabel.leadingAnchor constraintEqualToAnchor:self.textView.leadingAnchor constant:8.0],
            [self.textViewPlaceholderLabel.trailingAnchor constraintEqualToAnchor:self.textView.trailingAnchor constant:-8.0]
        ]];
        return self.textView;
    }

    self.textField = [[UITextField alloc] init];
    self.textField.translatesAutoresizingMaskIntoConstraints = NO;
    self.textField.backgroundColor = UIColor.clearColor;
    self.textField.textColor = self.style.primaryTextColor;
    self.textField.tintColor = self.style.accentColor;
    self.textField.font = self.style.inputFont;
    self.textField.semanticContentAttribute = PPFormEngineSemanticAttribute();
    self.textField.textAlignment = PPFormEngineTextAlignment();
    self.textField.delegate = self;
    [self.textField addTarget:self action:@selector(pp_textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];

    if (self.inputType == PPFormInputTypePicker) {
        self.textField.enabled = NO;
        self.textField.tintColor = UIColor.clearColor;
        self.textField.adjustsFontSizeToFitWidth = YES;
        self.textField.minimumFontSize = 11.5;

        self.pickerButton = [UIButton buttonWithType:UIButtonTypeCustom];
        self.pickerButton.translatesAutoresizingMaskIntoConstraints = NO;
        self.pickerButton.backgroundColor = UIColor.clearColor;
        self.pickerButton.semanticContentAttribute = PPFormEngineSemanticAttribute();
        [self.pickerButton addTarget:self action:@selector(pp_pickerTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.fieldSurface addSubview:self.pickerButton];

        UIImageSymbolConfiguration *iconConfig = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold];
        NSString *symbolName = self.style.groupedMode ? (Language.isRTL ? @"chevron.left" : @"chevron.right") : @"chevron.down";
        self.pickerIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbolName withConfiguration:iconConfig]];
        self.pickerIconView.translatesAutoresizingMaskIntoConstraints = NO;
        self.pickerIconView.tintColor = [self.style.secondaryTextColor colorWithAlphaComponent:0.86];
        [self.fieldSurface addSubview:self.pickerIconView];

        CGFloat chevronPad = (self.style.fieldHorizontalInset > 0) ? self.style.fieldHorizontalInset : 14.0;
        [NSLayoutConstraint activateConstraints:@[
            [self.pickerButton.topAnchor constraintEqualToAnchor:self.fieldSurface.topAnchor],
            [self.pickerButton.leadingAnchor constraintEqualToAnchor:self.fieldSurface.leadingAnchor],
            [self.pickerButton.trailingAnchor constraintEqualToAnchor:self.fieldSurface.trailingAnchor],
            [self.pickerButton.bottomAnchor constraintEqualToAnchor:self.fieldSurface.bottomAnchor],

            [self.pickerIconView.centerYAnchor constraintEqualToAnchor:self.fieldSurface.centerYAnchor],
            [self.pickerIconView.trailingAnchor constraintEqualToAnchor:self.fieldSurface.trailingAnchor constant:-chevronPad],
        ]];
    }

    return self.textField;
}

- (UIStackView *)pp_makeAttachmentZone {
    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 10.0;
    stack.distribution = UIStackViewDistributionFill;
    stack.userInteractionEnabled = YES;
    stack.semanticContentAttribute = PPFormEngineSemanticAttribute();

    self.attachmentImageView = [[UIImageView alloc] init];
    self.attachmentImageView.translatesAutoresizingMaskIntoConstraints = NO;
    self.attachmentImageView.contentMode = UIViewContentModeCenter;
    self.attachmentImageView.clipsToBounds = YES;
    self.attachmentImageView.backgroundColor = [self.style.fieldBackgroundColor colorWithAlphaComponent:0.64];
    self.attachmentImageView.tintColor = self.style.accentColor;
    self.attachmentImageView.layer.cornerRadius = self.style.attachmentThumbCornerRadius;
    if (@available(iOS 13.0, *)) self.attachmentImageView.layer.cornerCurve = kCACornerCurveContinuous;
    self.attachmentImageView.image = [UIImage systemImageNamed:@"doc.badge.plus"];
    [stack addArrangedSubview:self.attachmentImageView];
    [self.attachmentImageView.widthAnchor constraintEqualToConstant:self.style.attachmentThumbSize].active = YES;
    [self.attachmentImageView.heightAnchor constraintEqualToConstant:self.style.attachmentThumbSize].active = YES;

    UIStackView *textStack = [[UIStackView alloc] init];
    textStack.translatesAutoresizingMaskIntoConstraints = NO;
    textStack.axis = UILayoutConstraintAxisVertical;
    textStack.spacing = 3.0;
    textStack.alignment = UIStackViewAlignmentFill;
    textStack.semanticContentAttribute = PPFormEngineSemanticAttribute();
    [stack addArrangedSubview:textStack];

    self.attachmentTitleLabel = [[UILabel alloc] init];
    self.attachmentTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.attachmentTitleLabel.font = self.style.attachmentTitleFont;
    self.attachmentTitleLabel.textColor = self.style.primaryTextColor;
    self.attachmentTitleLabel.textAlignment = NSTextAlignmentNatural;
    self.attachmentTitleLabel.numberOfLines = 1;
    [textStack addArrangedSubview:self.attachmentTitleLabel];

    self.attachmentSubtitleLabel = [[UILabel alloc] init];
    self.attachmentSubtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.attachmentSubtitleLabel.font = self.style.attachmentSubtitleFont;
    self.attachmentSubtitleLabel.textColor = [self.style.secondaryTextColor colorWithAlphaComponent:0.82];
    self.attachmentSubtitleLabel.textAlignment = NSTextAlignmentNatural;
    self.attachmentSubtitleLabel.numberOfLines = 2;
    [textStack addArrangedSubview:self.attachmentSubtitleLabel];

    self.attachmentActivityView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.attachmentActivityView.translatesAutoresizingMaskIntoConstraints = NO;
    self.attachmentActivityView.hidesWhenStopped = YES;
    [stack addArrangedSubview:self.attachmentActivityView];

    self.attachmentRemoveButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.attachmentRemoveButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.attachmentRemoveButton.hidden = YES;
    [self.attachmentRemoveButton setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    self.attachmentRemoveButton.tintColor = [UIColor.systemRedColor colorWithAlphaComponent:0.72];
    [self.attachmentRemoveButton addTarget:self action:@selector(pp_removeAttachmentTapped) forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:self.attachmentRemoveButton];
    [self.attachmentRemoveButton.widthAnchor constraintEqualToConstant:28.0].active = YES;
    [self.attachmentRemoveButton.heightAnchor constraintEqualToConstant:28.0].active = YES;

    UIImageSymbolConfiguration *iconConfig = [UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold];
    NSString *chevronName = Language.isRTL ? @"chevron.left" : @"chevron.right";
    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:chevronName withConfiguration:iconConfig]];
    chevron.translatesAutoresizingMaskIntoConstraints = NO;
    chevron.tintColor = [self.style.secondaryTextColor colorWithAlphaComponent:0.72];
    [stack addArrangedSubview:chevron];
    [chevron.widthAnchor constraintEqualToConstant:14.0].active = YES;

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pp_attachmentTapped)];
    [stack addGestureRecognizer:tap];

    return stack;
}

- (void)applyConfig:(PPFormFieldConfig *)config {
    self.config = [config copy];
    self.titleLabel.text = config.title ?: @"";

    UIColor *placeholderColor = [self.style.secondaryTextColor colorWithAlphaComponent:0.66];
    NSAttributedString *attributedPlaceholder = [[NSAttributedString alloc] initWithString:config.placeholder ?: @""
                                                                                 attributes:@{
        NSFontAttributeName: self.style.placeholderFont,
        NSForegroundColorAttributeName: placeholderColor
    }];

    if (self.textField) {
        self.textField.attributedPlaceholder = attributedPlaceholder;
        self.textField.keyboardType = config.keyboardType;
        self.textField.text = config.value ?: @"";
        self.textField.enabled = config.enabled && config.inputType != PPFormInputTypePicker;
    }

    if (self.textView) {
        self.textView.keyboardType = config.keyboardType;
        self.textView.text = config.value ?: @"";
        self.textView.editable = config.enabled;
        self.textViewPlaceholderLabel.text = config.placeholder ?: @"";
        self.textViewPlaceholderLabel.hidden = self.textView.text.length > 0;
    }

    if (self.pickerButton) {
        self.pickerButton.accessibilityLabel = config.title ?: @"";
        self.pickerButton.accessibilityValue = (config.value.length > 0) ? config.value : (config.placeholder ?: @"");
    }

    self.enabled = config.enabled;
    self.hidden = config.hidden;
    self.alpha = config.enabled ? 1.0 : 0.55;

    [self setAttachmentTitle:config.attachmentTitle
                    subtitle:config.attachmentSubtitle
                       image:config.attachmentImage
                     loading:config.attachmentLoading
          removeButtonHidden:config.attachmentRemoveHidden];

    [self clearError];
}

- (NSString *)value {
    if (self.textView) return self.textView.text ?: @"";
    return self.textField.text ?: @"";
}

- (void)setValue:(NSString *)value {
    NSString *safeValue = value ?: @"";
    self.textField.text = safeValue;
    self.textView.text = safeValue;
    self.textViewPlaceholderLabel.hidden = safeValue.length > 0;
    if (self.pickerButton) {
        self.pickerButton.accessibilityValue = (safeValue.length > 0) ? safeValue : (self.config.placeholder ?: @"");
    }
}

- (void)pp_refreshDynamicLayerColorsAnimated:(BOOL)animated {
    UITraitCollection *tc = self.traitCollection ?: UITraitCollection.currentTraitCollection;
    BOOL hasError = !self.errorLabel.hidden;

    UIColor *resolvedFieldBorder = hasError
        ? [self.style.errorColor colorWithAlphaComponent:0.55]
        : (self.isEditingField
            ? [self.style.accentColor colorWithAlphaComponent:0.58]
            : self.style.fieldBorderColor);
    CGColorRef fieldBorderCG = [resolvedFieldBorder resolvedColorWithTraitCollection:tc].CGColor;
    CGFloat fieldBorderWidth = (hasError || self.isEditingField)
        ? MAX(self.style.fieldBorderWidth, 1.25)
        : self.style.fieldBorderWidth;

    CGColorRef cardBorderCG = [self.style.cardBorderColor resolvedColorWithTraitCollection:tc].CGColor;
    CGColorRef shadowCG = [self.style.shadowColor resolvedColorWithTraitCollection:tc].CGColor;

    void (^apply)(void) = ^{
        if (!self.style.groupedMode) {
            self.cardView.layer.borderColor = cardBorderCG;
            self.cardView.layer.shadowColor = shadowCG;
        }
        self.fieldSurface.layer.borderColor = fieldBorderCG;
        self.fieldSurface.layer.borderWidth = fieldBorderWidth;
    };

    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:apply completion:nil];
    } else {
        apply();
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
        [self pp_refreshDynamicLayerColorsAnimated:NO];
    }
}

- (void)setErrorText:(NSString *)errorText {
    NSString *safeError = errorText ?: @"";
    self.errorLabel.text = safeError;
    self.errorLabel.hidden = safeError.length == 0;
    [self pp_refreshDynamicLayerColorsAnimated:NO];
}

- (void)clearError {
    [self setErrorText:nil];
}

- (void)setAttachmentTitle:(NSString *)title
                  subtitle:(NSString *)subtitle
                     image:(UIImage *)image
                   loading:(BOOL)loading
        removeButtonHidden:(BOOL)removeButtonHidden {
    self.attachmentTitleLabel.text = title ?: @"";
    self.attachmentSubtitleLabel.text = subtitle ?: @"";
    self.attachmentRemoveButton.hidden = removeButtonHidden;

    if (image) {
        self.attachmentImageView.image = image;
        self.attachmentImageView.contentMode = UIViewContentModeScaleAspectFill;
    } else {
        self.attachmentImageView.image = [UIImage systemImageNamed:@"doc.badge.plus"];
        self.attachmentImageView.contentMode = UIViewContentModeCenter;
    }

    if (loading) {
        [self.attachmentActivityView startAnimating];
    } else {
        [self.attachmentActivityView stopAnimating];
    }
}

- (void)setAttachmentRemoveButtonHidden:(BOOL)hidden {
    self.attachmentRemoveButton.hidden = hidden;
}

- (void)setEnabled:(BOOL)enabled {
    _enabled = enabled;
    self.userInteractionEnabled = enabled;
    self.alpha = enabled ? 1.0 : 0.55;
    self.textField.enabled = enabled && self.inputType != PPFormInputTypePicker;
    self.textView.editable = enabled;
    self.pickerButton.enabled = enabled;
}

- (void)pp_textFieldDidChange:(UITextField *)textField {
    if (self.textChangeHandler) self.textChangeHandler(self, textField.text ?: @"");
}

- (void)pp_pickerTapped {
    if (self.pickerTapHandler) self.pickerTapHandler(self);
}

- (void)pp_attachmentTapped {
    if (self.attachmentTapHandler) self.attachmentTapHandler(self);
}

- (void)pp_removeAttachmentTapped {
    if (self.attachmentRemoveTapHandler) self.attachmentRemoveTapHandler(self);
}

- (void)textViewDidBeginEditing:(UITextView *)textView {
    self.isEditingField = YES;
    [self pp_refreshDynamicLayerColorsAnimated:YES];
    if ([self.externalTextViewDelegate respondsToSelector:@selector(textViewDidBeginEditing:)]) {
        [self.externalTextViewDelegate textViewDidBeginEditing:textView];
    }
}

- (void)textViewDidEndEditing:(UITextView *)textView {
    self.isEditingField = NO;
    [self pp_refreshDynamicLayerColorsAnimated:YES];
    if ([self.externalTextViewDelegate respondsToSelector:@selector(textViewDidEndEditing:)]) {
        [self.externalTextViewDelegate textViewDidEndEditing:textView];
    }
}

// Keep the engine as delegate while allowing host forms to validate edits
// and handle the return key, matching the existing external delegate bridge.
- (BOOL)textView:(UITextView *)textView shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text {
    if ([self.externalTextViewDelegate respondsToSelector:@selector(textView:shouldChangeTextInRange:replacementText:)]) {
        return [self.externalTextViewDelegate textView:textView shouldChangeTextInRange:range replacementText:text];
    }
    return YES;
}

- (void)textViewDidChange:(UITextView *)textView {
    self.textViewPlaceholderLabel.hidden = textView.text.length > 0;
    if ([self.externalTextViewDelegate respondsToSelector:@selector(textViewDidChange:)]) {
        [self.externalTextViewDelegate textViewDidChange:textView];
    }
    if (self.textChangeHandler) self.textChangeHandler(self, textView.text ?: @"");
}

- (BOOL)textFieldShouldBeginEditing:(UITextField *)textField {
    if ([self.externalTextFieldDelegate respondsToSelector:@selector(textFieldShouldBeginEditing:)]) {
        return [self.externalTextFieldDelegate textFieldShouldBeginEditing:textField];
    }
    return YES;
}

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    self.isEditingField = YES;
    [self pp_refreshDynamicLayerColorsAnimated:YES];
    if ([self.externalTextFieldDelegate respondsToSelector:@selector(textFieldDidBeginEditing:)]) {
        [self.externalTextFieldDelegate textFieldDidBeginEditing:textField];
    }
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    self.isEditingField = NO;
    [self pp_refreshDynamicLayerColorsAnimated:YES];
    if ([self.externalTextFieldDelegate respondsToSelector:@selector(textFieldDidEndEditing:)]) {
        [self.externalTextFieldDelegate textFieldDidEndEditing:textField];
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if ([self.externalTextFieldDelegate respondsToSelector:@selector(textFieldShouldReturn:)]) {
        return [self.externalTextFieldDelegate textFieldShouldReturn:textField];
    }
    [textField resignFirstResponder];
    return YES;
}

@end

@interface PPFormEngineView ()
@property (nonatomic, strong, readwrite) UIStackView *stackView;
@property (nonatomic, strong, readwrite) NSArray<PPFormFieldConfig *> *fields;
@property (nonatomic, strong, readwrite) NSDictionary<NSString *, PPFormFieldRowView *> *rowsByIdentifier;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *errorsByIdentifier;
@property (nonatomic, strong) NSMutableDictionary<NSString *, PPFormFieldConfig *> *mutableConfigsByIdentifier;
@property (nonatomic, strong) UIView *deckContainerView;
@end

@implementation PPFormEngineView

- (instancetype)initWithStyle:(PPFormStyle *)style {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _style = [style ?: [PPFormStyle defaultStyle] copy];
        _fields = @[];
        _rowsByIdentifier = @{};
        _errorsByIdentifier = [NSMutableDictionary dictionary];
        _mutableConfigsByIdentifier = [NSMutableDictionary dictionary];
        _validatesOnChange = NO;

        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.semanticContentAttribute = PPFormEngineSemanticAttribute();

        self.stackView = [[UIStackView alloc] init];
        self.stackView.translatesAutoresizingMaskIntoConstraints = NO;
        self.stackView.semanticContentAttribute = PPFormEngineSemanticAttribute();
        self.stackView.axis = self.style.layoutAxis;
        self.stackView.spacing = self.style.stackSpacing;
        self.stackView.alignment = (self.style.layoutAxis == UILayoutConstraintAxisHorizontal) ? UIStackViewAlignmentTop : UIStackViewAlignmentFill;
        self.stackView.distribution = (self.style.layoutAxis == UILayoutConstraintAxisHorizontal) ? UIStackViewDistributionFillEqually : UIStackViewDistributionFill;

        if (self.style.groupedMode) {
            self.deckContainerView = [[UIView alloc] init];
            self.deckContainerView.translatesAutoresizingMaskIntoConstraints = NO;
            self.deckContainerView.backgroundColor = self.style.cardBackgroundColor;
            self.deckContainerView.layer.cornerRadius = self.style.cardCornerRadius;
            if (@available(iOS 13.0, *)) self.deckContainerView.layer.cornerCurve = kCACornerCurveContinuous;
            self.deckContainerView.layer.borderWidth = self.style.cardBorderWidth;
            UITraitCollection *tc = self.traitCollection ?: UITraitCollection.currentTraitCollection;
            self.deckContainerView.layer.borderColor = [self.style.cardBorderColor resolvedColorWithTraitCollection:tc].CGColor;
            self.deckContainerView.layer.shadowColor = [self.style.shadowColor resolvedColorWithTraitCollection:tc].CGColor;
            self.deckContainerView.layer.shadowOffset = self.style.shadowOffset;
            self.deckContainerView.layer.shadowRadius = self.style.shadowRadius;
            self.deckContainerView.layer.shadowOpacity = self.style.shadowOpacity;
            self.deckContainerView.clipsToBounds = NO;
            [self addSubview:self.deckContainerView];

            [self.deckContainerView addSubview:self.stackView];

            [NSLayoutConstraint activateConstraints:@[
                [self.deckContainerView.topAnchor constraintEqualToAnchor:self.topAnchor],
                [self.deckContainerView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
                [self.deckContainerView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
                [self.deckContainerView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

                [self.stackView.topAnchor constraintEqualToAnchor:self.deckContainerView.topAnchor constant:4.0],
                [self.stackView.leadingAnchor constraintEqualToAnchor:self.deckContainerView.leadingAnchor],
                [self.stackView.trailingAnchor constraintEqualToAnchor:self.deckContainerView.trailingAnchor],
                [self.stackView.bottomAnchor constraintEqualToAnchor:self.deckContainerView.bottomAnchor constant:-4.0],
            ]];
        } else {
            [self addSubview:self.stackView];

            [NSLayoutConstraint activateConstraints:@[
                [self.stackView.topAnchor constraintEqualToAnchor:self.topAnchor],
                [self.stackView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
                [self.stackView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
                [self.stackView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            ]];
        }
    }
    return self;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (self.deckContainerView && [self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
        UITraitCollection *tc = self.traitCollection ?: UITraitCollection.currentTraitCollection;
        self.deckContainerView.layer.borderColor = [self.style.cardBorderColor resolvedColorWithTraitCollection:tc].CGColor;
        self.deckContainerView.layer.shadowColor = [self.style.shadowColor resolvedColorWithTraitCollection:tc].CGColor;
    }
}

- (void)setFields:(NSArray<PPFormFieldConfig *> *)fields {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setFields:fields];
        });
        return;
    }

    self.stackView.semanticContentAttribute = PPFormEngineSemanticAttribute();
    self.stackView.axis = self.style.layoutAxis;
    self.stackView.spacing = self.style.stackSpacing;
    self.stackView.alignment = (self.style.layoutAxis == UILayoutConstraintAxisHorizontal) ? UIStackViewAlignmentTop : UIStackViewAlignmentFill;
    self.stackView.distribution = (self.style.layoutAxis == UILayoutConstraintAxisHorizontal) ? UIStackViewDistributionFillEqually : UIStackViewDistributionFill;

    for (UIView *view in self.stackView.arrangedSubviews.copy) {
        [self.stackView removeArrangedSubview:view];
        [view removeFromSuperview];
    }

    NSMutableArray<PPFormFieldConfig *> *copiedFields = [NSMutableArray array];
    NSMutableDictionary<NSString *, PPFormFieldRowView *> *rows = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, PPFormFieldConfig *> *configs = [NSMutableDictionary dictionary];

    __weak typeof(self) weakSelf = self;

    for (PPFormFieldConfig *field in fields ?: @[]) {
        PPFormFieldConfig *config = [field copy];
        if (config.identifier.length == 0) continue;

        PPFormFieldRowView *row = [[PPFormFieldRowView alloc] initWithConfig:config style:self.style];
        if (!row) continue;

        row.textChangeHandler = ^(PPFormFieldRowView *rowView, NSString *value) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            PPFormFieldConfig *liveConfig = self.mutableConfigsByIdentifier[config.identifier];
            if (!liveConfig) return;
            liveConfig.value = value ?: @"";
            if (self.validatesOnChange) {
                [self validate];
            }
            if (liveConfig.textChangeBlock) {
                liveConfig.textChangeBlock(liveConfig, value ?: @"");
            }
        };

        row.pickerTapHandler = ^(PPFormFieldRowView *rowView) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            PPFormFieldConfig *liveConfig = self.mutableConfigsByIdentifier[config.identifier];
            if (!liveConfig) return;
            if (liveConfig.pickerTapBlock) {
                liveConfig.pickerTapBlock(liveConfig, rowView);
            }
        };

        row.attachmentTapHandler = ^(PPFormFieldRowView *rowView) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            PPFormFieldConfig *liveConfig = self.mutableConfigsByIdentifier[config.identifier];
            if (!liveConfig) return;
            if (liveConfig.attachmentTapBlock) {
                liveConfig.attachmentTapBlock(liveConfig, rowView);
            }
        };

        row.attachmentRemoveTapHandler = ^(PPFormFieldRowView *rowView) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            PPFormFieldConfig *liveConfig = self.mutableConfigsByIdentifier[config.identifier];
            if (!liveConfig) return;
            if (liveConfig.attachmentRemoveBlock) {
                liveConfig.attachmentRemoveBlock(liveConfig, rowView);
            }
        };

        if (self.style.groupedMode && self.style.layoutAxis == UILayoutConstraintAxisVertical && copiedFields.count > 0) {
            UIView *dividerContainer = [[UIView alloc] init];
            dividerContainer.translatesAutoresizingMaskIntoConstraints = NO;
            dividerContainer.backgroundColor = UIColor.clearColor;

            UIView *hairline = [[UIView alloc] init];
            hairline.translatesAutoresizingMaskIntoConstraints = NO;
            hairline.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
                return tc.userInterfaceStyle == UIUserInterfaceStyleDark
                    ? [UIColor colorWithWhite:1.0 alpha:0.07]
                    : [UIColor colorWithRed:0.25 green:0.17 blue:0.18 alpha:0.06];
            }];
            [dividerContainer addSubview:hairline];

            [NSLayoutConstraint activateConstraints:@[
                [dividerContainer.heightAnchor constraintEqualToConstant:PPFormPixel()],
                [hairline.topAnchor constraintEqualToAnchor:dividerContainer.topAnchor],
                [hairline.bottomAnchor constraintEqualToAnchor:dividerContainer.bottomAnchor],
                [hairline.leadingAnchor constraintEqualToAnchor:dividerContainer.leadingAnchor constant:18.0],
                [hairline.trailingAnchor constraintEqualToAnchor:dividerContainer.trailingAnchor constant:-18.0]
            ]];
            [self.stackView addArrangedSubview:dividerContainer];
        }

        [self.stackView addArrangedSubview:row];

        [copiedFields addObject:config];
        rows[config.identifier] = row;
        configs[config.identifier] = config;
    }

    _fields = copiedFields.copy;
    _rowsByIdentifier = rows.copy;
    _mutableConfigsByIdentifier = configs.mutableCopy;
    [self.errorsByIdentifier removeAllObjects];
}

- (PPFormFieldRowView *)rowForIdentifier:(NSString *)identifier {
    return self.rowsByIdentifier[identifier ?: @""];
}

- (PPFormFieldConfig *)configForIdentifier:(NSString *)identifier {
    return self.mutableConfigsByIdentifier[identifier ?: @""];
}

- (NSString *)valueForIdentifier:(NSString *)identifier {
    PPFormFieldRowView *row = [self rowForIdentifier:identifier];
    return [row value] ?: @"";
}

- (void)setValue:(NSString *)value forIdentifier:(NSString *)identifier {
    PPFormFieldConfig *config = [self configForIdentifier:identifier];
    PPFormFieldRowView *row = [self rowForIdentifier:identifier];
    if (!config || !row) return;
    config.value = value ?: @"";
    [row setValue:value ?: @""];
}

- (NSDictionary<NSString *,NSString *> *)values {
    NSMutableDictionary<NSString *, NSString *> *values = [NSMutableDictionary dictionary];
    for (PPFormFieldConfig *config in self.fields) {
        values[config.identifier] = [self valueForIdentifier:config.identifier] ?: @"";
    }
    return values.copy;
}

- (void)setValues:(NSDictionary<NSString *,NSString *> *)values {
    [values enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *obj, BOOL *stop) {
        (void)stop;
        [self setValue:obj forIdentifier:key];
    }];
}

- (BOOL)validate {
    [self.errorsByIdentifier removeAllObjects];

    for (PPFormFieldConfig *config in self.fields) {
        if (config.hidden) {
            [[self rowForIdentifier:config.identifier] clearError];
            continue;
        }

        NSString *value = [self valueForIdentifier:config.identifier];
        NSString *error = nil;

        if (config.required && [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length == 0) {
            NSString *format = PPFormEngineLocalizedString(@"form_required_error_format", @"%@ is required");
            error = [NSString stringWithFormat:format, config.title.length ? config.title : config.identifier];
        }

        if (!error && config.validationBlock) {
            error = config.validationBlock(value ?: @"", config);
        }

        PPFormFieldRowView *row = [self rowForIdentifier:config.identifier];
        if (error.length > 0) {
            self.errorsByIdentifier[config.identifier] = error;
            [row setErrorText:error];
        } else {
            [row clearError];
        }
    }

    return self.errorsByIdentifier.count == 0;
}

- (NSDictionary<NSString *,NSString *> *)validationErrors {
    return self.errorsByIdentifier.copy;
}

- (void)clearErrors {
    [self.errorsByIdentifier removeAllObjects];
    for (PPFormFieldRowView *row in self.rowsByIdentifier.allValues) {
        [row clearError];
    }
}

- (void)setErrorText:(NSString *)errorText forIdentifier:(NSString *)identifier {
    PPFormFieldRowView *row = [self rowForIdentifier:identifier];
    if (errorText.length > 0) {
        self.errorsByIdentifier[identifier ?: @""] = errorText;
        [row setErrorText:errorText];
    } else {
        [self.errorsByIdentifier removeObjectForKey:identifier ?: @""];
        [row clearError];
    }
}

- (void)setFieldHidden:(BOOL)hidden identifier:(NSString *)identifier animated:(BOOL)animated {
    PPFormFieldConfig *config = [self configForIdentifier:identifier];
    PPFormFieldRowView *row = [self rowForIdentifier:identifier];
    if (!config || !row) return;

    config.hidden = hidden;

    void (^changes)(void) = ^{
        row.alpha = hidden ? 0.0 : 1.0;
        row.hidden = hidden;
        [self layoutIfNeeded];
    };

    if (animated) {
        if (!hidden) {
            row.hidden = NO;
            row.alpha = 0.0;
        }
        [UIView animateWithDuration:0.22 animations:changes];
    } else {
        changes();
    }
}

- (void)setFieldEnabled:(BOOL)enabled identifier:(NSString *)identifier {
    PPFormFieldConfig *config = [self configForIdentifier:identifier];
    PPFormFieldRowView *row = [self rowForIdentifier:identifier];
    if (!config || !row) return;
    config.enabled = enabled;
    row.enabled = enabled;
}

- (void)setAttachmentForIdentifier:(NSString *)identifier
                              title:(NSString *)title
                           subtitle:(NSString *)subtitle
                              image:(UIImage *)image
                            loading:(BOOL)loading
                 removeButtonHidden:(BOOL)removeButtonHidden {
    PPFormFieldConfig *config = [self configForIdentifier:identifier];
    PPFormFieldRowView *row = [self rowForIdentifier:identifier];
    if (!config || !row) return;

    config.attachmentTitle = title;
    config.attachmentSubtitle = subtitle;
    config.attachmentImage = image;
    config.attachmentLoading = loading;
    config.attachmentRemoveHidden = removeButtonHidden;

    [row setAttachmentTitle:title subtitle:subtitle image:image loading:loading removeButtonHidden:removeButtonHidden];
}

@end
