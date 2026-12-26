#import "AddNewAd.h"
#import "PPAuthScaffoldView.h"
#import "PPImageCollection.h"
#import "PPMenuHelper.h"
#import "PPFormEngine.h"
#import "LocationPickerViewController.h"
#import "ZYCircleProgressView.h"
#import "PPSelectOptionViewController.h"
#import <Pure_Pets-Swift.h>
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <float.h>
#import "Lottie.h"
#import <lottie_ios_Oc/Lottie.h>
@import FirebaseAuth;
@import FirebaseFirestore;
@import FirebaseStorage;

static NSString * const PPAddNewAdUploadErrorDomain = @"PPAddNewAdUploadErrorDomain";
static NSString * const PPAddNewAdLanguageDidChangeNotification = @"LanguageDidChangeNotification";
static NSString * const PPAddNewAdDraftDefaultsPrefix = @"pp.add_pet_ad.draft";
static NSString * const PPAddNewAdDraftFormDataKey = @"formData";
static NSString * const PPAddNewAdDraftImagePathsKey = @"imagePaths";
static NSString * const PPAddNewAdDraftMediaMutatedKey = @"didMutateMedia";
static NSString * const PPAdGenderDraftKey = @"gender";
static NSString * const PPAdGenderValueMale = @"male";
static NSString * const PPAdGenderValueFemale = @"female";
static NSString * const PPAdGenderValueUndefined = @"undefined";
static CGFloat const PPAddNewAdDraftImageMaxPixelSize = 1800.0;

static NSString * const PPAdTextFieldCellID  = @"PPAdTextFieldCell";
static NSString * const PPAdSelectorCellID   = @"PPAdSelectorCell";
static NSString * const PPAdSwitchCellID     = @"PPAdSwitchCell";
static NSString * const PPAdTextViewCellID   = @"PPAdTextViewCell";
static NSString * const PPAdPairFieldCellID  = @"PPAdPairFieldCell";

static inline BOOL PPIsValidAdCoordinate(CLLocationCoordinate2D coordinate) {
    if (!isfinite(coordinate.latitude) || !isfinite(coordinate.longitude)) return NO;
    if (coordinate.latitude < -90.0 || coordinate.latitude > 90.0) return NO;
    if (coordinate.longitude < -180.0 || coordinate.longitude > 180.0) return NO;
    if (fabs(coordinate.latitude) < DBL_EPSILON && fabs(coordinate.longitude) < DBL_EPSILON) return NO;
    return YES;
}

static const CGFloat kPPAdCellHorizontalInset = 20.0;
static const CGFloat kPPAdCellVerticalInset   = 10.0;

static inline UIFont *PPAdScaledFont(UIFont *font, UIFontTextStyle textStyle) {
    if (!font) return [UIFont preferredFontForTextStyle:textStyle];
    if (@available(iOS 11.0, *)) {
        return [[UIFontMetrics metricsForTextStyle:textStyle] scaledFontForFont:font];
    }
    return font;
}

static inline UIColor *PPAdFormAccentColor(void) {
    return UIColor.ppPrimary ?: UIColor.systemPinkColor;
}

static inline UIColor *PPAdFormPrimaryTextColor(void) {
    return UIColor.ppTextPrimary ?: UIColor.labelColor;
}

static inline UIColor *PPAdFormSurfaceColor(void) {
    return UIColor.ppSurface ?: UIColor.secondarySystemBackgroundColor;
}

static inline UIColor *PPAdFormMutedSurfaceColor(void) {
    return UIColor.ppBackground ?: UIColor.systemGroupedBackgroundColor;
}

static inline UIColor *PPAdFormBorderColor(void) {
    return UIColor.ppSurfaceBorder ?: UIColor.separatorColor;
}

static inline UISemanticContentAttribute PPAdCurrentSemanticAttribute(void) {
    return Language.isRTL
        ? UISemanticContentAttributeForceRightToLeft
        : UISemanticContentAttributeForceLeftToRight;
}

static inline NSTextAlignment PPAdCurrentTextAlignment(void) {
    return Language.alignmentForCurrentLanguage;
}

static inline NSString *PPAdForwardSymbolName(void) {
    return Language.isRTL ? @"arrow.left" : @"arrow.right";
}

@interface PPAdBaseCell : UITableViewCell
- (void)applyDisabledState:(BOOL)disabled;
@end

@implementation PPAdBaseCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.contentView.backgroundColor = UIColor.clearColor;
        self.clipsToBounds = NO;
        self.contentView.clipsToBounds = NO;
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.semanticContentAttribute = PPAdCurrentSemanticAttribute();
        self.contentView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    }
    return self;
}

- (void)setFrame:(CGRect)frame
{
    frame.origin.x = kPPAdCellHorizontalInset;
    frame.size.width -= kPPAdCellHorizontalInset * 2.0;
    frame.origin.y += kPPAdCellVerticalInset * 0.5;
    frame.size.height -= kPPAdCellVerticalInset;
    if (frame.size.width  < 0.0) frame.size.width  = 0.0;
    if (frame.size.height < 0.0) frame.size.height = 0.0;
    [super setFrame:frame];
}

- (void)applyDisabledState:(BOOL)disabled
{
    self.contentView.alpha = disabled ? 0.58 : 1.0;
}

@end

#pragma mark - PPAdFormField

typedef NS_ENUM(NSInteger, PPAdFieldType) {
    PPAdFieldTypeText,
    PPAdFieldTypeInteger,
    PPAdFieldTypeSelector,
    PPAdFieldTypeSwitch,
    PPAdFieldTypeTextView
};

@interface PPAdFormField : NSObject
@property (nonatomic, copy) NSString *tag;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *placeholder;
@property (nonatomic, strong) id value;
@property (nonatomic, assign) PPAdFieldType fieldType;
@property (nonatomic, assign) BOOL required;
@property (nonatomic, assign) BOOL disabled;
@property (nonatomic, assign) CGFloat height;
@property (nonatomic, strong) NSArray *selectorOptions;
@property (nonatomic, copy) NSString *selectorTitle;
@property (nonatomic, copy) void(^onChangeBlock)(id oldValue, id newValue);
@property (nonatomic, strong) PPAdFormField *pairedField;
@end

@implementation PPAdFormField
- (instancetype)init {
    self = [super init];
    if (self) { _height = 52.0; _required = NO; _disabled = NO; }
    return self;
}
@end

#pragma mark - PPAdGenderOption

@interface PPAdGenderOption : NSObject
@property (nonatomic, copy, readonly) NSString *storageValue;
@property (nonatomic, copy, readonly) NSString *localizedTitle;
@property (nonatomic, copy, readonly) NSString *systemImageName;
+ (instancetype)optionWithStorageValue:(NSString *)storageValue
                        localizedTitle:(NSString *)localizedTitle
                        systemImageName:(NSString *)systemImageName;
- (NSString *)formDisplayText;
@end

@implementation PPAdGenderOption

+ (instancetype)optionWithStorageValue:(NSString *)storageValue
                        localizedTitle:(NSString *)localizedTitle
                        systemImageName:(NSString *)systemImageName
{
    PPAdGenderOption *option = [PPAdGenderOption new];
    option->_storageValue = [storageValue ?: @"" copy];
    option->_localizedTitle = [localizedTitle ?: @"" copy];
    option->_systemImageName = [systemImageName ?: @"" copy];
    return option;
}

- (NSString *)formDisplayText
{
    return self.localizedTitle ?: @"";
}

- (NSString *)description
{
    return self.formDisplayText;
}

- (BOOL)isEqual:(id)object
{
    if (self == object) return YES;
    if (![object isKindOfClass:PPAdGenderOption.class]) return NO;
    PPAdGenderOption *other = (PPAdGenderOption *)object;
    return [self.storageValue isEqualToString:other.storageValue];
}

- (NSUInteger)hash
{
    return self.storageValue.hash;
}

@end

#pragma mark - Studio Redesign Components

@interface PPDashedAddMediaButton : UIButton
@property (nonatomic, strong) CAShapeLayer *dashLayer;
@end

@implementation PPDashedAddMediaButton
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _dashLayer = [CAShapeLayer layer];
        _dashLayer.strokeColor = [UIColor colorWithRed:0.39 green:0.40 blue:0.95 alpha:0.45].CGColor;
        _dashLayer.fillColor = nil;
        _dashLayer.lineDashPattern = @[@4, @4];
        _dashLayer.lineWidth = 1.5;
        [self.layer addSublayer:_dashLayer];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _dashLayer.frame = self.bounds;
    _dashLayer.path = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:16.0].CGPath;
}
@end

@interface PPRadarProgressRingView : UIView
@property (nonatomic, strong) CAShapeLayer *trackLayer;
@property (nonatomic, strong) CAShapeLayer *progressLayer;
@property (nonatomic, strong) UILabel *percentLabel;
@property (nonatomic, assign) NSInteger currentPercentage;
- (void)setProgress:(CGFloat)progress animated:(BOOL)animated;
@end

@implementation PPRadarProgressRingView
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _trackLayer = [CAShapeLayer layer];
        _trackLayer.fillColor = nil;
        _trackLayer.lineWidth = 4.5;
        _trackLayer.strokeColor = [UIColor colorWithRed:0.98 green:0.55 blue:0.25 alpha:0.18].CGColor;
        [self.layer addSublayer:_trackLayer];

        _progressLayer = [CAShapeLayer layer];
        _progressLayer.fillColor = nil;
        _progressLayer.lineWidth = 4.5;
        _progressLayer.lineCap = kCALineCapRound;
        _progressLayer.strokeColor = [UIColor colorWithRed:0.98 green:0.55 blue:0.25 alpha:1.0].CGColor;
        _progressLayer.strokeEnd = 0.0;
        [self.layer addSublayer:_progressLayer];

        _percentLabel = [[UILabel alloc] init];
        _percentLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _percentLabel.font = [GM boldFontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0 weight:UIFontWeightBold];
        _percentLabel.textColor = PPAdFormPrimaryTextColor();
        _percentLabel.textAlignment = NSTextAlignmentCenter;
        _percentLabel.text = @"0%";
        [self addSubview:_percentLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_percentLabel.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_percentLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]
        ]];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    if (side <= 0.0) return;
    CGFloat radius = (side - 4.5) / 2.0;
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    UIBezierPath *circlePath = [UIBezierPath bezierPathWithArcCenter:center
                                                              radius:radius
                                                          startAngle:-M_PI_2
                                                            endAngle:3.0 * M_PI_2
                                                           clockwise:YES];
    _trackLayer.path = circlePath.CGPath;
    _progressLayer.path = circlePath.CGPath;
}

- (void)setProgress:(CGFloat)progress animated:(BOOL)animated {
    CGFloat clamped = MAX(0.0, MIN(1.0, progress));
    NSInteger pct = (NSInteger)round(clamped * 100.0);
    _currentPercentage = pct;
    _percentLabel.text = [NSString stringWithFormat:@"%ld%%", (long)pct];

    UIColor *tintColor = (pct >= 100)
        ? [UIColor colorWithRed:0.06 green:0.73 blue:0.51 alpha:1.0]
        : [UIColor colorWithRed:0.98 green:0.48 blue:0.18 alpha:1.0];
    _progressLayer.strokeColor = tintColor.CGColor;

    if (animated) {
        CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        anim.fromValue = @(_progressLayer.strokeEnd);
        anim.toValue = @(clamped);
        anim.duration = 0.4;
        anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [_progressLayer addAnimation:anim forKey:@"progressAnim"];
    }
    _progressLayer.strokeEnd = clamped;
}
@end

#pragma mark - PPAdPairedFieldSlotView

@interface PPAdPairedFieldSlotView : UIControl <UITextFieldDelegate>
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *valueLabel;
@property (nonatomic, strong) UIImageView *chevronView;
@property (nonatomic, strong) UITextField *textField;
@property (nonatomic, strong) UISwitch *toggleSwitch;
@property (nonatomic, strong) PPAdFormField *field;
@property (nonatomic, assign) BOOL effectiveDisabled;
@property (nonatomic, copy) void(^onSelectField)(PPAdFormField *field);
@property (nonatomic, copy) void(^onTextChanged)(PPAdFormField *field, NSString *text);
@property (nonatomic, copy) void(^onSwitchChanged)(PPAdFormField *field, BOOL isOn);
- (void)configureWithField:(PPAdFormField *)field disabled:(BOOL)disabled;
@end

@implementation PPAdPairedFieldSlotView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = PPAdFormSurfaceColor();
        self.clipsToBounds = NO;
        self.layer.cornerRadius = 20.0;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.0;
        [self pp_setBorderColor:PPAdFormBorderColor()];
        [self pp_setShadowColor:[UIColor colorWithWhite:0.0 alpha:1.0]];
        self.layer.shadowOpacity = 0.045;
        self.layer.shadowRadius = 10.0;
        self.layer.shadowOffset = CGSizeMake(0.0, 5.0);
        self.semanticContentAttribute = PPAdCurrentSemanticAttribute();
        [self addTarget:self action:@selector(pp_handleTap) forControlEvents:UIControlEventTouchUpInside];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _titleLabel.font = [GM boldFontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
        _titleLabel.textColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.82];
        _titleLabel.textAlignment = PPAdCurrentTextAlignment();
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        _titleLabel.minimumScaleFactor = 0.76;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_titleLabel];

        _valueLabel = [[UILabel alloc] init];
        _valueLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _valueLabel.font = [GM MidFontWithSize:14.5] ?: [UIFont systemFontOfSize:14.5 weight:UIFontWeightMedium];
        _valueLabel.textColor = PPAdFormPrimaryTextColor();
        _valueLabel.textAlignment = PPAdCurrentTextAlignment();
        _valueLabel.adjustsFontSizeToFitWidth = YES;
        _valueLabel.minimumScaleFactor = 0.72;
        _valueLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_valueLabel];

        _chevronView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:PPAdForwardSymbolName()]];
        _chevronView.translatesAutoresizingMaskIntoConstraints = NO;
        _chevronView.tintColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.56];
        _chevronView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_chevronView];

        _textField = [[UITextField alloc] init];
        _textField.translatesAutoresizingMaskIntoConstraints = NO;
        _textField.font = [GM MidFontWithSize:14.5] ?: [UIFont systemFontOfSize:14.5 weight:UIFontWeightMedium];
        _textField.textColor = PPAdFormPrimaryTextColor();
        _textField.textAlignment = PPAdCurrentTextAlignment();
        _textField.semanticContentAttribute = PPAdCurrentSemanticAttribute();
        _textField.backgroundColor = UIColor.clearColor;
        _textField.delegate = self;
        _textField.returnKeyType = UIReturnKeyDone;
        _textField.clearButtonMode = UITextFieldViewModeNever;
        _textField.adjustsFontSizeToFitWidth = YES;
        _textField.minimumFontSize = 10.0;
        [_textField addTarget:self action:@selector(pp_textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];
        [self addSubview:_textField];

        _toggleSwitch = [[UISwitch alloc] init];
        _toggleSwitch.translatesAutoresizingMaskIntoConstraints = NO;
        _toggleSwitch.onTintColor = PPAdFormAccentColor();
        _toggleSwitch.transform = CGAffineTransformMakeScale(0.84, 0.84);
        [_toggleSwitch addTarget:self action:@selector(pp_switchDidChange:) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_toggleSwitch];

        [_toggleSwitch setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [_toggleSwitch setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [_valueLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        [_textField setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

        [NSLayoutConstraint activateConstraints:@[
            [_titleLabel.topAnchor constraintEqualToAnchor:self.topAnchor constant:9.0],
            [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14.0],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14.0],
            [_titleLabel.heightAnchor constraintGreaterThanOrEqualToConstant:14.0],

            [_chevronView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14.0],
            [_chevronView.centerYAnchor constraintEqualToAnchor:_valueLabel.centerYAnchor],
            [_chevronView.widthAnchor constraintEqualToConstant:10.0],
            [_chevronView.heightAnchor constraintEqualToConstant:10.0],

            [_valueLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
            [_valueLabel.trailingAnchor constraintEqualToAnchor:_chevronView.leadingAnchor constant:-6.0],
            [_valueLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:7.0],
            [_valueLabel.bottomAnchor constraintLessThanOrEqualToAnchor:self.bottomAnchor constant:-8.0],

            [_textField.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
            [_textField.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14.0],
            [_textField.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:5.0],
            [_textField.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-7.0],
            [_textField.heightAnchor constraintGreaterThanOrEqualToConstant:24.0],

            [_toggleSwitch.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:4.0],
            [_toggleSwitch.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-10.0],
            [_toggleSwitch.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.leadingAnchor constant:10.0],
            [_toggleSwitch.bottomAnchor constraintLessThanOrEqualToAnchor:self.bottomAnchor constant:-4.0]
        ]];
    }
    return self;
}

- (NSString *)pp_displayValueForField:(PPAdFormField *)field
{
    id value = field.value;
    if (!value) {
        return nil;
    }
    if ([value isKindOfClass:NSString.class]) {
        return (NSString *)value;
    }
    if ([value respondsToSelector:@selector(formDisplayText)]) {
        return [value performSelector:@selector(formDisplayText)];
    }
    if ([value respondsToSelector:@selector(KindName)]) {
        return [value performSelector:@selector(KindName)];
    }
    if ([value respondsToSelector:@selector(SubKindName)]) {
        return [value performSelector:@selector(SubKindName)];
    }
    return [NSString stringWithFormat:@"%@", value];
}

- (void)configureWithField:(PPAdFormField *)field disabled:(BOOL)disabled
{
    self.field = field;
    self.effectiveDisabled = disabled;
    self.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.titleLabel.textAlignment = PPAdCurrentTextAlignment();
    self.valueLabel.textAlignment = PPAdCurrentTextAlignment();
    self.textField.textAlignment = PPAdCurrentTextAlignment();
    self.textField.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.chevronView.image = [UIImage systemImageNamed:PPAdForwardSymbolName()];

    self.titleLabel.text = field.title ?: @"";
    BOOL isSelector = (field.fieldType == PPAdFieldTypeSelector);
    BOOL isText = (field.fieldType == PPAdFieldTypeText || field.fieldType == PPAdFieldTypeInteger);
    BOOL isSwitch = (field.fieldType == PPAdFieldTypeSwitch);

    self.valueLabel.hidden = !isSelector;
    self.chevronView.hidden = !isSelector || disabled;
    self.textField.hidden = !isText;
    self.toggleSwitch.hidden = !isSwitch;

    self.enabled = !disabled;
    self.userInteractionEnabled = !disabled;
    BOOL lockedDisplayValue = disabled && isSelector && field.value != nil;
    self.alpha = lockedDisplayValue ? 1.0 : (disabled ? 0.56 : 1.0);
    self.textField.enabled = !disabled;
    self.toggleSwitch.enabled = !disabled;

    if (isSelector) {
        NSString *displayValue = [self pp_displayValueForField:field];
        if (displayValue.length > 0) {
            self.valueLabel.text = displayValue;
            self.valueLabel.textColor = PPAdFormAccentColor();
        } else {
            self.valueLabel.text = field.placeholder ?: field.selectorTitle;
            self.valueLabel.textColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.68];
        }
    } else if (isText) {
        UIColor *placeholderColor = [UIColor.placeholderTextColor colorWithAlphaComponent:0.70];
        self.textField.attributedPlaceholder = field.placeholder.length
            ? [[NSAttributedString alloc] initWithString:field.placeholder
                                             attributes:@{NSForegroundColorAttributeName: placeholderColor}]
            : nil;
        self.textField.keyboardType = (field.fieldType == PPAdFieldTypeInteger) ? UIKeyboardTypeNumberPad : UIKeyboardTypeDefault;
        self.textField.text = field.value ? [NSString stringWithFormat:@"%@", field.value] : @"";
    } else if (isSwitch) {
        self.toggleSwitch.on = [field.value boolValue];
    }
}

- (void)pp_handleTap
{
    if (self.effectiveDisabled || self.field.fieldType != PPAdFieldTypeSelector) {
        return;
    }
    if (self.onSelectField) {
        self.onSelectField(self.field);
    }
}

- (void)pp_textFieldDidChange:(UITextField *)textField
{
    if (self.onTextChanged) {
        self.onTextChanged(self.field, textField.text);
    }
}

- (void)pp_switchDidChange:(UISwitch *)sender
{
    if (self.onSwitchChanged) {
        self.onSwitchChanged(self.field, sender.isOn);
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    [textField resignFirstResponder];
    return YES;
}

@end

#pragma mark - PPAdPairFieldCell

@interface PPAdPairFieldCell : PPAdBaseCell
@property (nonatomic, strong) UIStackView *fieldStackView;
@property (nonatomic, strong) PPAdPairedFieldSlotView *primarySlotView;
@property (nonatomic, strong) PPAdPairedFieldSlotView *secondarySlotView;
@property (nonatomic, copy) void(^onSelectField)(PPAdFormField *field);
@property (nonatomic, copy) void(^onTextChanged)(PPAdFormField *field, NSString *text);
@property (nonatomic, copy) void(^onSwitchChanged)(PPAdFormField *field, BOOL isOn);
- (void)configureWithPrimaryField:(PPAdFormField *)primaryField
                   secondaryField:(PPAdFormField *)secondaryField
                   primaryDisabled:(BOOL)primaryDisabled
                 secondaryDisabled:(BOOL)secondaryDisabled;
@end

@implementation PPAdPairFieldCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _primarySlotView = [[PPAdPairedFieldSlotView alloc] initWithFrame:CGRectZero];
        _primarySlotView.translatesAutoresizingMaskIntoConstraints = NO;

        _secondarySlotView = [[PPAdPairedFieldSlotView alloc] initWithFrame:CGRectZero];
        _secondarySlotView.translatesAutoresizingMaskIntoConstraints = NO;

        _fieldStackView = [[UIStackView alloc] initWithArrangedSubviews:@[_primarySlotView, _secondarySlotView]];
        _fieldStackView.translatesAutoresizingMaskIntoConstraints = NO;
        _fieldStackView.axis = UILayoutConstraintAxisHorizontal;
        _fieldStackView.alignment = UIStackViewAlignmentFill;
        _fieldStackView.distribution = UIStackViewDistributionFillEqually;
        _fieldStackView.spacing = 14.0;
        _fieldStackView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
        [self.contentView addSubview:_fieldStackView];

        __weak typeof(self) weakSelf = self;
        void (^selectBlock)(PPAdFormField *) = ^(PPAdFormField *field) {
            if (weakSelf.onSelectField) weakSelf.onSelectField(field);
        };
        void (^textBlock)(PPAdFormField *, NSString *) = ^(PPAdFormField *field, NSString *text) {
            if (weakSelf.onTextChanged) weakSelf.onTextChanged(field, text);
        };
        void (^switchBlock)(PPAdFormField *, BOOL) = ^(PPAdFormField *field, BOOL isOn) {
            if (weakSelf.onSwitchChanged) weakSelf.onSwitchChanged(field, isOn);
        };

        _primarySlotView.onSelectField = selectBlock;
        _primarySlotView.onTextChanged = textBlock;
        _primarySlotView.onSwitchChanged = switchBlock;
        _secondarySlotView.onSelectField = selectBlock;
        _secondarySlotView.onTextChanged = textBlock;
        _secondarySlotView.onSwitchChanged = switchBlock;

        [NSLayoutConstraint activateConstraints:@[
            [_fieldStackView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:8.0],
            [_fieldStackView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [_fieldStackView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [_fieldStackView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-8.0]
        ]];
    }
    return self;
}

- (void)configureWithPrimaryField:(PPAdFormField *)primaryField
                   secondaryField:(PPAdFormField *)secondaryField
                  primaryDisabled:(BOOL)primaryDisabled
                secondaryDisabled:(BOOL)secondaryDisabled
{
    self.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.contentView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.fieldStackView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    [self.primarySlotView configureWithField:primaryField disabled:primaryDisabled];
    [self.secondarySlotView configureWithField:secondaryField disabled:secondaryDisabled];
}

@end

#pragma mark - PPAdTextFieldCell

@interface PPAdTextFieldCell : PPAdBaseCell <UITextFieldDelegate>
@property (nonatomic, strong) PPInsetLabel *titleLabel;
@property (nonatomic, strong) UITextField *textField;
@property (nonatomic, copy) void(^onValueChanged)(NSString *text);
@end

@implementation PPAdTextFieldCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _titleLabel = [[PPInsetLabel alloc] init];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _titleLabel.font = [GM boldFontWithSize:13.0] ?: [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
        _titleLabel.textColor = PPAdFormPrimaryTextColor();
        _titleLabel.textAlignment = PPAdCurrentTextAlignment();
        _titleLabel.textInsets = UIEdgeInsetsMake(3, 3, 3, 3);
        [self.contentView addSubview:_titleLabel];

        _textField = [[UITextField alloc] init];
        _textField.translatesAutoresizingMaskIntoConstraints = NO;
        _textField.font = [GM MidFontWithSize:16.0] ?: [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];
        _textField.textColor = PPAdFormPrimaryTextColor();
        _textField.textAlignment = PPAdCurrentTextAlignment();
        _textField.semanticContentAttribute = PPAdCurrentSemanticAttribute();
        _textField.backgroundColor = UIColor.clearColor;
        _textField.delegate = self;
        _textField.returnKeyType = UIReturnKeyDone;
        _textField.clearButtonMode = UITextFieldViewModeWhileEditing;
        [_textField addTarget:self action:@selector(textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];
        [self.contentView addSubview:_textField];

        [NSLayoutConstraint activateConstraints:@[
            [_titleLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:10.0],
            [_titleLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:18.0],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-18.0],
            [_titleLabel.heightAnchor constraintGreaterThanOrEqualToConstant:12.0],
            [_textField.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:8.0],
            [_textField.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
            [_textField.trailingAnchor constraintEqualToAnchor:_titleLabel.trailingAnchor],
            [_textField.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-10.0],
            [_textField.heightAnchor constraintGreaterThanOrEqualToConstant:24.0]
        ]];
    }
    return self;
}

- (void)configureWithField:(PPAdFormField *)field {
    self.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.contentView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.titleLabel.text = field.title;
    self.titleLabel.textAlignment = PPAdCurrentTextAlignment();
    self.textField.textAlignment = PPAdCurrentTextAlignment();
    self.textField.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    
    UIColor *placeholderColor = [UIColor.placeholderTextColor colorWithAlphaComponent:0.75];
    self.textField.attributedPlaceholder = field.placeholder.length
        ? [[NSAttributedString alloc] initWithString:field.placeholder
                                         attributes:@{NSForegroundColorAttributeName: placeholderColor}]
        : nil;
    self.textField.enabled = !field.disabled;
    if (field.fieldType == PPAdFieldTypeInteger) {
        self.textField.keyboardType = UIKeyboardTypeNumberPad;
        self.textField.text = field.value ? [NSString stringWithFormat:@"%@", field.value] : @"";
    } else {
        self.textField.keyboardType = UIKeyboardTypeDefault;
        self.textField.text = [field.value isKindOfClass:NSString.class] ? field.value : @"";
    }
    [self applyDisabledState:field.disabled];
}

- (void)textFieldDidChange:(UITextField *)textField {
    if (self.onValueChanged) self.onValueChanged(textField.text);
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}
@end

#pragma mark - PPAdSelectorCell

@interface PPAdSelectorCell : PPAdBaseCell
@property (nonatomic, strong) UILabel *fieldTitleLabel;
@property (nonatomic, strong) UILabel *valueLabel;
@property (nonatomic, strong) UIImageView *chevronView;
@end

@implementation PPAdSelectorCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _fieldTitleLabel = [[UILabel alloc] init];
        _fieldTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _fieldTitleLabel.font = [GM boldFontWithSize:13.0] ?: [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
        _fieldTitleLabel.textColor = PPAdFormPrimaryTextColor();
        _fieldTitleLabel.textAlignment = PPAdCurrentTextAlignment();
        [self.contentView addSubview:_fieldTitleLabel];

        _valueLabel = [[UILabel alloc] init];
        _valueLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _valueLabel.font = [GM MidFontWithSize:16.0] ?: [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];
        _valueLabel.textColor = PPAdFormPrimaryTextColor();
        _valueLabel.textAlignment = PPAdCurrentTextAlignment();
        [self.contentView addSubview:_valueLabel];

        _chevronView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:PPAdForwardSymbolName()]];
        _chevronView.translatesAutoresizingMaskIntoConstraints = NO;
        _chevronView.tintColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.62];
        _chevronView.contentMode = UIViewContentModeScaleAspectFit;
        [self.contentView addSubview:_chevronView];

        [_fieldTitleLabel setContentHuggingPriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];
        [_valueLabel setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        [_valueLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

        [NSLayoutConstraint activateConstraints:@[
            [_fieldTitleLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:14.0],
            [_fieldTitleLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:18.0],
            [_fieldTitleLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-18.0],
            [_fieldTitleLabel.heightAnchor constraintGreaterThanOrEqualToConstant:12.0],
            [_chevronView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor constant:10.0],
            [_chevronView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-18.0],
            [_chevronView.widthAnchor constraintEqualToConstant:14.0],
            [_chevronView.heightAnchor constraintEqualToConstant:14.0],

            [_valueLabel.leadingAnchor constraintEqualToAnchor:_fieldTitleLabel.leadingAnchor],
            [_valueLabel.topAnchor constraintEqualToAnchor:_fieldTitleLabel.bottomAnchor constant:8.0],
            [_valueLabel.trailingAnchor constraintEqualToAnchor:_chevronView.leadingAnchor constant:-12.0],
            [_valueLabel.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-14.0]
        ]];
    }
    return self;
}

- (void)configureWithField:(PPAdFormField *)field {
    self.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.contentView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.fieldTitleLabel.text = field.title;
    self.fieldTitleLabel.textAlignment = PPAdCurrentTextAlignment();
    self.valueLabel.textAlignment = PPAdCurrentTextAlignment();
    self.chevronView.image = [UIImage systemImageNamed:PPAdForwardSymbolName()];
    NSString *displayValue = nil;
    if (field.value) {
        if ([field.value isKindOfClass:NSString.class]) {
            displayValue = (NSString *)field.value;
        } else if ([field.value respondsToSelector:@selector(formDisplayText)]) {
            displayValue = [field.value performSelector:@selector(formDisplayText)];
        } else if ([field.value respondsToSelector:@selector(KindName)]) {
            displayValue = [field.value performSelector:@selector(KindName)];
        } else if ([field.value respondsToSelector:@selector(SubKindName)]) {
            displayValue = [field.value performSelector:@selector(SubKindName)];
        } else {
            displayValue = [NSString stringWithFormat:@"%@", field.value];
        }
    }
    if (displayValue.length > 0) {
        self.valueLabel.text = displayValue;
        self.valueLabel.textColor = PPAdFormAccentColor();
    } else {
        self.valueLabel.text = field.placeholder ?: field.selectorTitle;
        self.valueLabel.textColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.68];
    }
    self.userInteractionEnabled = !field.disabled;
    [self applyDisabledState:field.disabled];
}
@end

#pragma mark - PPAdSwitchCell

@interface PPAdSwitchCell : PPAdBaseCell
@property (nonatomic, strong) UILabel *fieldTitleLabel;
@property (nonatomic, strong) UISwitch *toggleSwitch;
@property (nonatomic, copy) void(^onSwitchChanged)(BOOL isOn);
@end

@implementation PPAdSwitchCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _fieldTitleLabel = [[UILabel alloc] init];
        _fieldTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _fieldTitleLabel.font = [GM MidFontWithSize:15.0] ?: [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
        _fieldTitleLabel.textColor = PPAdFormPrimaryTextColor();
        _fieldTitleLabel.textAlignment = PPAdCurrentTextAlignment();
        [self.contentView addSubview:_fieldTitleLabel];

        _toggleSwitch = [[UISwitch alloc] init];
        _toggleSwitch.onTintColor = PPAdFormAccentColor();
        _toggleSwitch.translatesAutoresizingMaskIntoConstraints = NO;
        [_toggleSwitch addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        [self.contentView addSubview:_toggleSwitch];

        [NSLayoutConstraint activateConstraints:@[
            [_fieldTitleLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:18.0],
            [_fieldTitleLabel.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_fieldTitleLabel.heightAnchor constraintGreaterThanOrEqualToConstant:12.0],
            
            [_toggleSwitch.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-18.0],
            [_toggleSwitch.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_fieldTitleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_toggleSwitch.leadingAnchor constant:-12.0],
            [self.contentView.heightAnchor constraintGreaterThanOrEqualToConstant:72.0]
        ]];
    }
    return self;
}

- (void)configureWithField:(PPAdFormField *)field {
    self.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.contentView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.fieldTitleLabel.text = field.title;
    self.fieldTitleLabel.textAlignment = PPAdCurrentTextAlignment();
    self.toggleSwitch.on = [field.value boolValue];
    self.toggleSwitch.enabled = !field.disabled;
    [self applyDisabledState:field.disabled];
}

- (void)switchChanged:(UISwitch *)sender {
    if (self.onSwitchChanged) self.onSwitchChanged(sender.isOn);
}
@end

#pragma mark - PPAdTextViewCell

@interface PPAdTextViewCell : PPAdBaseCell <UITextViewDelegate>
@property (nonatomic, strong) UILabel *fieldTitleLabel;
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) UILabel *placeholderLabel;
@property (nonatomic, copy) void(^onTextChanged)(NSString *text);
@end

static NSString *PPAdCellLocalizedString(NSString *key, NSString *fallback) {
    static NSString * const PPMissingSentinel = @"__PP_MISSING__";
    NSString *value = key.length > 0 ? [Language get:key alter:PPMissingSentinel] : nil;
    if ([value isKindOfClass:NSString.class] && value.length > 0 && ![value isEqualToString:PPMissingSentinel]) {
        return value;
    }
    return fallback ?: @"";
}

@implementation PPAdTextViewCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _fieldTitleLabel = [[UILabel alloc] init];
        _fieldTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _fieldTitleLabel.font = [GM boldFontWithSize:13.0] ?: [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
        _fieldTitleLabel.textColor = PPAdFormPrimaryTextColor();
        _fieldTitleLabel.textAlignment = PPAdCurrentTextAlignment();
        [self.contentView addSubview:_fieldTitleLabel];

        _textView = [[UITextView alloc] init];
        _textView.translatesAutoresizingMaskIntoConstraints = NO;
        _textView.font = [GM MidFontWithSize:16.0] ?: [UIFont systemFontOfSize:16.0 weight:UIFontWeightRegular];
        _textView.textColor = PPAdFormPrimaryTextColor();
        _textView.backgroundColor = UIColor.clearColor;
        _textView.textAlignment = PPAdCurrentTextAlignment();
        _textView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
        _textView.textContainerInset = UIEdgeInsetsZero;
        _textView.textContainer.lineFragmentPadding = 0.0;
        _textView.delegate = self;
        _textView.scrollEnabled = NO;
        [self.contentView addSubview:_textView];

        _placeholderLabel = [[UILabel alloc] init];
        _placeholderLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _placeholderLabel.font = _textView.font;
        _placeholderLabel.textColor = [UIColor.placeholderTextColor colorWithAlphaComponent:0.72];
        _placeholderLabel.textAlignment = PPAdCurrentTextAlignment();
        [_textView addSubview:_placeholderLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_fieldTitleLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:14.0],
            [_fieldTitleLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:18.0],
            [_fieldTitleLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-18.0],
            [_fieldTitleLabel.heightAnchor constraintGreaterThanOrEqualToConstant:12.0],
            
            [_textView.topAnchor constraintEqualToAnchor:_fieldTitleLabel.bottomAnchor constant:8.0],
            [_textView.leadingAnchor constraintEqualToAnchor:_fieldTitleLabel.leadingAnchor],
            [_textView.trailingAnchor constraintEqualToAnchor:_fieldTitleLabel.trailingAnchor],
            [_textView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-14.0],
            [_textView.heightAnchor constraintGreaterThanOrEqualToConstant:116.0],

            [_placeholderLabel.topAnchor constraintEqualToAnchor:_textView.topAnchor],
            [_placeholderLabel.leadingAnchor constraintEqualToAnchor:_textView.leadingAnchor constant:2.0],
            [_placeholderLabel.trailingAnchor constraintEqualToAnchor:_textView.trailingAnchor]
        ]];
    }
    return self;
}

- (void)configureWithField:(PPAdFormField *)field {
    self.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.contentView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.fieldTitleLabel.text = field.title ?: PPAdCellLocalizedString(@"enter_description", @"Description");
    self.fieldTitleLabel.textAlignment = PPAdCurrentTextAlignment();
    self.textView.textAlignment = PPAdCurrentTextAlignment();
    self.textView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.textView.text = [field.value isKindOfClass:NSString.class] ? field.value : @"";
    self.placeholderLabel.text = field.placeholder;
    self.placeholderLabel.textAlignment = PPAdCurrentTextAlignment();
    self.placeholderLabel.hidden = (self.textView.text.length > 0);
    self.textView.editable = !field.disabled;
    [self applyDisabledState:field.disabled];
}

- (void)textViewDidChange:(UITextView *)textView {
    self.placeholderLabel.hidden = (textView.text.length > 0);
    if (self.onTextChanged) self.onTextChanged(textView.text);
}
@end

@interface AddNewAd ()<UISheetPresentationControllerDelegate,UIAdaptivePresentationControllerDelegate,UITextFieldDelegate,PPImageCollectionDelegate>
// form + data
@property (nonatomic, strong) PPFormEngineView *basicFormView;
@property (nonatomic, strong) PPFormEngineView *petFormView;
@property (nonatomic, strong) PPFormEngineView *listingFormView;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *contentStack;
@property (nonatomic, strong) NSLayoutConstraint *heroHeightConstraint;
@property (nonatomic, strong) FileUploadManager *uploadManager;

@property (nonatomic, strong) PetAd *adModel;
@property (nonatomic, strong) MainKindsModel *selectedKind;
@property (assign) BOOL presented;
@property (nonatomic, weak) UIView *ppFloatingBar;
@property (nonatomic, weak) UIButton *ppFloatingBarDoneButton;

@property (nonatomic, strong) NSArray<PetImageItem *> *finalImageItems;
@property (nonatomic, strong) UIBarButtonItem *ppUploadSpinnerItem;
@property (nonatomic, strong) UIBarButtonItem *ppOriginalRightItem;
@property (nonatomic, strong) UIActivityIndicatorView *ppUploadSpinner;
@property (nonatomic, strong) PPPhotoBrowserBridge *photoBrowserBridge;
@property (nonatomic, strong) UIView *prefillLoadingView;
@property (nonatomic, strong) UIActivityIndicatorView *prefillLoadingSpinner;
@property (nonatomic, strong) UILabel *prefillLoadingLabel;
@property (nonatomic, strong) UIView *uploadProgressOverlay;
@property (nonatomic, strong) ZYCircleProgressView *uploadCircleProgressView;
@property (nonatomic, strong) UILabel *uploadProgressValueLabel;
@property (nonatomic, strong) UILabel *uploadProgressTitleLabel;
@property (nonatomic, strong) UIView *backgroundGlowViewTop;
@property (nonatomic, strong) UIView *backgroundGlowViewBottom;
@property (nonatomic, strong) UIView *formHeroContainerView;
@property (nonatomic, strong) UIView *formHeroCardView;
@property (nonatomic, strong) UILabel *formHeroEyebrowLabel;
@property (nonatomic, strong) UILabel *formHeroTitleLabel;
@property (nonatomic, strong) UILabel *formHeroSubtitleLabel;
@property (nonatomic, strong) UILabel *formHeroMetaLabel;
@property (nonatomic, strong) UIView *imageCollectionFooterContainerView;
@property (nonatomic, assign) BOOL isSubmittingAd;
@property (nonatomic, assign) BOOL isPrefillInProgress;
@property (nonatomic, copy) NSString *createFlowAdID;
@property (nonatomic, assign) BOOL didMutateMediaAfterPrefill;
@property (nonatomic, assign) BOOL hasUserModifiedForm;
@property (nonatomic, assign) BOOL isHydratingFormData;
@property (nonatomic, assign) BOOL isHydratingMedia;
@property (nonatomic, assign) BOOL formDisabled;
@property (nonatomic, assign) CGFloat lastAppliedFormHeroHeaderHeight;
@property (nonatomic, assign) CGFloat lastAppliedFormHeroHeaderWidth;
@property (nonatomic, assign) CGFloat lastAppliedImageCollectionFooterWidth;
@property (nonatomic, assign) BOOL selectorSheetFocusActive;

// Studio Redesign Properties
@property (nonatomic, strong) UIView *studioApexHeaderView;
@property (nonatomic, strong) UILabel *studioHeaderTitleLabel;
@property (nonatomic, strong) UILabel *studioHeaderSubtitleLabel;
@property (nonatomic, strong) UILabel *studioHeaderProgressTitleLabel;
@property (nonatomic, strong) UIButton *studioHeaderCloseButton;
@property (nonatomic, strong) UIStackView *studioHeaderStackView;
@property (nonatomic, strong) UIStackView *studioHeaderTitleRow;
@property (nonatomic, strong) UIStackView *studioHeaderProgressMetaStack;
@property (nonatomic, strong) UIView *studioComposerWorkspaceView;
@property (nonatomic, strong) UIProgressView *studioReadinessProgressView;
@property (nonatomic, strong) UILabel *studioReadinessPercentLabel;
@property (nonatomic, strong) UILabel *studioRadarAdviceLabel;
@property (nonatomic, strong) UIView *studioMediaCardView;
@property (nonatomic, strong) UILabel *studioMediaCountBadgeLabel;
@property (nonatomic, strong) UIScrollView *studioMediaScrollView;
@property (nonatomic, strong) UIStackView *studioMediaThumbnailsStack;
@property (nonatomic, strong) UIView *studioCategoryCardView;
@property (nonatomic, strong) UIView *studioAppearanceCardView;
@property (nonatomic, strong) UIButton *studioGenderMaleButton;
@property (nonatomic, strong) UIButton *studioGenderFemaleButton;
@property (nonatomic, strong) UIButton *studioGenderUndefinedButton;
@property (nonatomic, strong) UIView *studioListingCardView;
@property (nonatomic, strong) UIView *studioFloatingDockView;
@property (nonatomic, strong) UIButton *studioDockHeroButton;
@property (nonatomic, strong) UIActivityIndicatorView *studioDockSpinner;
@property (nonatomic, assign) BOOL studioPublishDockVisible;
@property (nonatomic, assign) BOOL studioDidInitializePublishDockState;
@property (nonatomic, assign) NSUInteger studioDockVisibilityAnimationGeneration;
@property (nonatomic, assign) CGFloat activeKeyboardOverlapHeight;

- (void)initBase;
- (UIView *)pp_buildApexHeaderView;
- (void)pp_refreshStudioHeaderLocalization;
- (void)pp_refreshFloatingDockLocalization;
- (void)pp_handleMainKindsUpdated:(NSNotification *)note;
- (NSString *)pp_localizedKindDisplayName:(nullable MainKindsModel *)kind;
- (NSString *)pp_localizedSubKindDisplayName:(nullable SubKindModel *)subKind;
- (BOOL)pp_isListingReadyToPublish;
- (CGAffineTransform)pp_hiddenPublishDockTransform;
- (void)pp_setPublishDockVisible:(BOOL)visible animated:(BOOL)animated;
- (void)pp_updateScrollViewBottomInsetAnimated:(BOOL)animated;
- (NSArray<PPAdGenderOption *> *)pp_genderSelectorOptions;
- (nullable PPAdGenderOption *)pp_genderOptionFromValue:(id _Nullable)value;
- (nullable PPAdGenderOption *)pp_genderOptionForAdModel;
- (void)pp_applyGenderSelectionToAdModel:(id _Nullable)value;
- (void)pp_animateInvalidFormRow:(PPFormFieldRowView *)row;
- (NSString *)pp_localizedMediaIndexText:(NSInteger)index;
@end


@implementation AddNewAd

- (void)initBase {
    if (!self.editingAd && self.initialAd) {
        self.editingAd = self.initialAd;
    }

    if (self.editingAd) {
        self.mode = AdEditorModeEdit;
    }

    if (!self.adModel) {
        if (self.mode == AdEditorModeEdit && self.editingAd) {
            self.adModel = [[PetAd alloc] initWithDictionary:[self.editingAd toFirestoreDictionary]
                                                  documentID:self.editingAd.adID];
            self.adModel.adID = self.editingAd.adID;
            self.adModel.ownerID = self.editingAd.ownerID;
            self.adModel.postedDate = self.editingAd.postedDate;
            if (self.adModel.status == 0) {
                self.adModel.status = self.editingAd.status;
            }
            if (self.adModel.visibility == 0) {
                self.adModel.visibility = self.editingAd.visibility;
            }
        } else {
            self.adModel = [[PetAd alloc] init];
            self.adModel.gender = PPAdGenderValueUndefined;
        }
    }

    if (self.selectedMainKind) {
        self.selectedKind = self.selectedMainKind;
        self.adModel.category = self.selectedMainKind.ID;
    } else if (!self.selectedKind && self.adModel.category > 0) {
        self.selectedKind = [MKM mainKindForID:self.adModel.category];
    }

    if (!self.uploadManager) {
        self.uploadManager = [[FileUploadManager alloc] init];
    }
    [self setBackAndCorners];
}

- (UIColor *)pp_adCanvasColor
{
    return UIColor.ppBackground ?: UIColor.systemGroupedBackgroundColor;
}

- (UIColor *)pp_adSurfaceColor
{
    return UIColor.ppSurface ?: UIColor.secondarySystemBackgroundColor;
}

- (UIColor *)pp_adSurfaceBorderColor
{
    return UIColor.ppSurfaceBorder ?: UIColor.separatorColor;
}

- (void)pp_applyAdCanvasBackground
{
    UIColor *canvasColor = [self pp_adCanvasColor];
    self.view.backgroundColor = canvasColor;
    self.view.opaque = YES;
    self.navigationController.view.backgroundColor = canvasColor;

    self.scrollView.backgroundColor = UIColor.clearColor;
    self.scrollView.opaque = NO;
}


- (UIBarButtonItem *)pp_uploadSpinnerBarItem
{
    if (self.ppUploadSpinnerItem) {
        return self.ppUploadSpinnerItem;
    }

    UIActivityIndicatorViewStyle style =
        UIActivityIndicatorViewStyleMedium;

    UIActivityIndicatorView *spinner =
        [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:style];

    spinner.color = AppPrimaryClr;
    spinner.hidesWhenStopped = YES;
    [spinner startAnimating];

    self.ppUploadSpinner = spinner;
    self.ppUploadSpinnerItem =
        [[UIBarButtonItem alloc] initWithCustomView:spinner];

    return self.ppUploadSpinnerItem;
}


- (instancetype)initWithCoordinator:(id)coordinator {
      self = [super init];
      if (self) {
          _coordinator = coordinator;
      }
      return self;
  }


- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - viewDidLoad (Fixed)

- (void)viewDidLoad {
    [super viewDidLoad];
    self.presented=NO;
    self.lastAppliedFormHeroHeaderHeight = 0.0;
    self.lastAppliedFormHeroHeaderWidth = 0.0;
    self.lastAppliedImageCollectionFooterWidth = 0.0;
    self.isHydratingFormData = YES;
    self.isHydratingMedia = NO;
    self.hasUserModifiedForm = NO;
    self.view.semanticContentAttribute = PPAdCurrentSemanticAttribute();

    [self initBase];
    [self setupImageCollection];
    [self initForm];
    [self setBackAndCorners];
    [self pp_applyAdCanvasBackground];
    [self setupPrefillLoadingUI];
    [self setupUploadProgressUI];
    // The Home canvas is a quiet semantic surface; no extra glow backdrop is installed.
    // [self setupFormHeroHeader];
    // [self pp_updateFormHeroHeaderLayoutIfNeeded];
    self.photoBrowserBridge = [PPPhotoBrowserBridge new];
    self.photoBrowserBridge.useArabic = Language.isRTL;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handleLanguageDidChange:)
                                                 name:PPAddNewAdLanguageDidChangeNotification
                                               object:nil];
    if (![PPLanguageDidChangeNotification isEqualToString:PPAddNewAdLanguageDidChangeNotification]) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(pp_handleLanguageDidChange:)
                                                     name:PPLanguageDidChangeNotification
                                                   object:nil];
    }
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handleMainKindsUpdated:)
                                                 name:PPMainKindsUpdatedNotification
                                               object:nil];
    [self pp_refreshMediaLocalizedText];
    if (![self restoreDraftIfNeeded]) {
        [self configureForEditingIfNeeded];
    }
    self.isHydratingFormData = NO;
    [self pp_syncGenderButtonsState];
    [self pp_refreshStudioMediaThumbnails];
    [self pp_updateStudioReadinessRadarAnimated:NO];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pp_dismissKeyboard)];
    tap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:tap];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_keyboardWillShow:)
                                                 name:UIKeyboardWillShowNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_keyboardWillHide:)
                                                 name:UIKeyboardWillHideNotification
                                               object:nil];
}

- (void)pp_keyboardWillShow:(NSNotification *)note {
    NSDictionary *info = note.userInfo;
    CGRect kbFrame = [info[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect convertedFrame = [self.view convertRect:kbFrame fromView:nil];
    CGFloat kbHeight = CGRectGetHeight(self.view.bounds) - convertedFrame.origin.y;
    if (kbHeight < 0) kbHeight = 0;

    self.activeKeyboardOverlapHeight = kbHeight;
    NSTimeInterval duration = [info[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions curve = [info[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue] << 16;

    [UIView animateWithDuration:duration delay:0.0 options:curve animations:^{
        [self pp_updateScrollViewBottomInsetAnimated:NO];
    } completion:nil];
}

- (void)pp_keyboardWillHide:(NSNotification *)note {
    NSDictionary *info = note.userInfo;
    self.activeKeyboardOverlapHeight = 0.0;
    NSTimeInterval duration = [info[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions curve = [info[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue] << 16;

    [UIView animateWithDuration:duration delay:0.0 options:curve animations:^{
        [self pp_updateScrollViewBottomInsetAnimated:NO];
    } completion:nil];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self pp_updateDynamicBorderColors];
        }
    }
    if (previousTraitCollection &&
        UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory) !=
        UIContentSizeCategoryIsAccessibilityCategory(previousTraitCollection.preferredContentSizeCategory)) {
        [self pp_rebuildFormFields];
    }
}

- (void)pp_updateDynamicBorderColors {
    UIColor *resolvedBorder = [[self pp_adSurfaceBorderColor] resolvedColorWithTraitCollection:self.traitCollection];
    self.studioComposerWorkspaceView.backgroundColor = [self pp_adSurfaceColor];
    self.studioComposerWorkspaceView.layer.borderColor = resolvedBorder.CGColor;
    self.studioFloatingDockView.backgroundColor = [self pp_adSurfaceColor];
}

- (void)pp_dismissKeyboard {
    [self.view endEditing:YES];
}

#pragma mark - Media Access (PPImageCollection)

- (NSString *)pp_localizedStringForKey:(NSString *)key fallback:(NSString *)fallback
{
    if (key.length == 0) {
        return fallback ?: @"";
    }
    static NSString * const PPMissingLocalizationSentinel = @"__PP_MISSING__";
    NSString *value = [Language get:key alter:PPMissingLocalizationSentinel];
    if (![value isKindOfClass:NSString.class] || value.length == 0 || [value isEqualToString:PPMissingLocalizationSentinel]) {
        return fallback ?: @"";
    }
    return value;
}

- (NSString *)pp_localizedKindDisplayName:(nullable MainKindsModel *)kind
{
    if (!kind) return @"";
    NSString *primary = Language.isRTL ? kind.KindNameAr : kind.KindNameEn;
    NSString *secondary = Language.isRTL ? kind.KindNameEn : kind.KindNameAr;
    NSString *resolved = primary.length > 0 ? primary : (secondary.length > 0 ? secondary : kind.KindName);
    return [PPSafeString(resolved) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (NSString *)pp_localizedSubKindDisplayName:(nullable SubKindModel *)subKind
{
    if (!subKind) return @"";
    NSString *primary = Language.isRTL ? subKind.SubKindNameAr : subKind.SubKindNameEn;
    NSString *secondary = Language.isRTL ? subKind.SubKindNameEn : subKind.SubKindNameAr;
    NSString *resolved = primary.length > 0 ? primary : (secondary.length > 0 ? secondary : subKind.SubKindName);
    return [PPSafeString(resolved) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (void)pp_refreshMediaLocalizedText
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self pp_refreshMediaLocalizedText];
        });
        return;
    }

    self.photoBrowserBridge.useArabic = Language.isRTL;
    self.imageCollection.useArabic = Language.isRTL;
    self.imageCollection.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    NSString *title = [self pp_localizedStringForKey:@"add.images.here"
                                             fallback:@"Add images here"];
    [self.imageCollection setTitle:title icon:nil];
}

- (void)pp_setSubmitEnabled:(BOOL)enabled
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.ppOriginalRightItem) {
            self.ppOriginalRightItem.enabled = enabled;
        }
        self.navigationItem.rightBarButtonItem.enabled = enabled;

        UIButton *button = self.studioDockHeroButton;
        if (!button) return;

        BOOL isSubmitting = (!enabled && self.isSubmittingAd);
        button.enabled = enabled;
        button.alpha = (enabled || isSubmitting) ? 1.0 : 0.45;

        if (isSubmitting) {
            [button setImage:nil forState:UIControlStateNormal];
            [self.studioDockSpinner startAnimating];
        } else {
            UIImageSymbolConfiguration *symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
            NSString *symbolName = (self.mode == AdEditorModeEdit) ? @"checkmark" : @"paperplane.fill";
            [button setImage:[UIImage systemImageNamed:symbolName withConfiguration:symbolConfig] forState:UIControlStateNormal];
            [self.studioDockSpinner stopAnimating];
        }
    });
}

- (void)pp_setMediaLoadingVisible:(BOOL)visible
                          textKey:(NSString *)textKey
                         fallback:(NSString *)fallback
{
    NSString *text = [self pp_localizedStringForKey:textKey fallback:fallback];
    dispatch_async(dispatch_get_main_queue(), ^{
        self.prefillLoadingLabel.text = text;
        [self setPrefillLoadingVisible:visible];
    });
}

- (void)pp_handleLanguageDidChange:(NSNotification *)note
{
    (void)note;
    self.view.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.scrollView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.contentStack.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.imageCollectionFooterContainerView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    [self pp_refreshStudioHeaderLocalization];
    [self pp_refreshFloatingDockLocalization];
    [self pp_refreshMediaLocalizedText];
    self.uploadProgressTitleLabel.text = [self pp_localizedStringForKey:@"uploading_images" fallback:@"Uploading images..."];
    [self pp_refreshFormHeroContent];
    [self pp_rebuildFormFields];
    [self pp_updateImageCollectionFooterLayoutIfNeeded];
}

- (void)pp_handleMainKindsUpdated:(NSNotification *)note
{
    (void)note;
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self pp_handleMainKindsUpdated:note];
        });
        return;
    }

    NSArray<MainKindsModel *> *kinds = [MKM visibleMainKindsSnapshot];
    if (kinds.count == 0) {
        kinds = [MKM.MainKindsArray copy];
    }
    if (self.adModel.category > 0) {
        MainKindsModel *refreshedKind = [MKM mainKindForID:self.adModel.category];
        if (!refreshedKind) {
            for (MainKindsModel *candidate in kinds) {
                if ([candidate isKindOfClass:MainKindsModel.class] && candidate.ID == self.adModel.category) {
                    refreshedKind = candidate;
                    break;
                }
            }
        }
        if (refreshedKind) {
            self.selectedKind = refreshedKind;
            [self.basicFormView setValue:[self pp_localizedKindDisplayName:refreshedKind] forIdentifier:kcategory];
            [self.basicFormView setFieldEnabled:(self.selectedMainKind == nil ? YES : NO) identifier:kcategory];
            [self.basicFormView setFieldEnabled:(refreshedKind.SubKindsArray.count > 0) identifier:ksubcategory];
            if (self.adModel.subcategory > 0) {
                SubKindModel *sub = [refreshedKind subKindForID:self.adModel.subcategory];
                if (sub) {
                    [self.basicFormView setValue:[self pp_localizedSubKindDisplayName:sub] forIdentifier:ksubcategory];
                }
            }
        }
    }
}

- (NSArray<UIImage *> *)safeMediaOutputArray {
    return [self.imageCollection allImages] ?: @[];
}

- (NSInteger)safeMediaOutputCount {
    return [self.imageCollection imageCount];
}

- (void)safeAddImage:(UIImage *)image {
    [self.imageCollection addImage:image];
}

- (void)safeReplaceImageAtIndex:(NSInteger)index withImage:(UIImage *)image {
    [self.imageCollection replaceImageAtIndex:index withImage:image];
}

- (void)safeRemoveImageAtIndex:(NSInteger)index {
    [self.imageCollection removeImageAtIndex:index];
}

- (void)safeClearAllImages {
    [self.imageCollection clearAllImages];
}

- (void)setupPrefillLoadingUI
{
    self.prefillLoadingView = [[UIView alloc] init];
    self.prefillLoadingView.translatesAutoresizingMaskIntoConstraints = NO;
    self.prefillLoadingView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.6];
    self.prefillLoadingView.layer.cornerRadius = 12;
    self.prefillLoadingView.layer.masksToBounds = YES;
    self.prefillLoadingView.hidden = YES;

    self.prefillLoadingSpinner =
        [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.prefillLoadingSpinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.prefillLoadingSpinner.color = UIColor.whiteColor;

    self.prefillLoadingLabel = [[UILabel alloc] init];
    self.prefillLoadingLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.prefillLoadingLabel.font = [GM MidFontWithSize:12];
    self.prefillLoadingLabel.textColor = UIColor.whiteColor;
    NSString *loadingText = [self pp_localizedStringForKey:@"loading_images" fallback:@""];
    self.prefillLoadingLabel.text = loadingText.length ? loadingText : [self pp_localizedStringForKey:@"Loading" fallback:@"Loading..."];

    [self.prefillLoadingView addSubview:self.prefillLoadingSpinner];
    [self.prefillLoadingView addSubview:self.prefillLoadingLabel];
    UIView *loadingHostView = self.imageCollectionFooterContainerView ?: self.view;
    [loadingHostView addSubview:self.prefillLoadingView];

    [NSLayoutConstraint activateConstraints:@[
        [self.prefillLoadingView.centerXAnchor constraintEqualToAnchor:loadingHostView.centerXAnchor],
        [self.prefillLoadingView.centerYAnchor constraintEqualToAnchor:loadingHostView.centerYAnchor],
        [self.prefillLoadingSpinner.leadingAnchor constraintEqualToAnchor:self.prefillLoadingView.leadingAnchor constant:10],
        [self.prefillLoadingSpinner.centerYAnchor constraintEqualToAnchor:self.prefillLoadingView.centerYAnchor],
        [self.prefillLoadingLabel.leadingAnchor constraintEqualToAnchor:self.prefillLoadingSpinner.trailingAnchor constant:8],
        [self.prefillLoadingLabel.trailingAnchor constraintEqualToAnchor:self.prefillLoadingView.trailingAnchor constant:-10],
        [self.prefillLoadingLabel.topAnchor constraintEqualToAnchor:self.prefillLoadingView.topAnchor constant:8],
        [self.prefillLoadingLabel.bottomAnchor constraintEqualToAnchor:self.prefillLoadingView.bottomAnchor constant:-8]
    ]];
}

- (void)setupUploadProgressUI
{
    UIView *overlay = [[UIView alloc] init];
    overlay.translatesAutoresizingMaskIntoConstraints = NO;
    overlay.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.62];
    overlay.layer.cornerRadius = 16.0;
    overlay.layer.masksToBounds = YES;
    overlay.userInteractionEnabled = NO;
    overlay.hidden = YES;

    ZYCircleProgressView *circleView = [[ZYCircleProgressView alloc] init];
    circleView.translatesAutoresizingMaskIntoConstraints = NO;
    [circleView updateConfig:^(ZYCircleProgressViewConfig *config) {
        config.lineWidth = 8.0;
        config.backLineColor = [[UIColor whiteColor] colorWithAlphaComponent:0.25];
        config.progressLineColor = AppPrimaryClr;
    }];
    circleView.progress = 0.0;

    UILabel *valueLabel = [[UILabel alloc] init];
    valueLabel.translatesAutoresizingMaskIntoConstraints = NO;
    valueLabel.font = [GM MidFontWithSize:16];
    valueLabel.textColor = UIColor.whiteColor;
    valueLabel.textAlignment = NSTextAlignmentCenter;
    valueLabel.text = @"0%";

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.font = [GM MidFontWithSize:12];
    titleLabel.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.92];
    titleLabel.textAlignment = NSTextAlignmentCenter;
    titleLabel.text = [self pp_localizedStringForKey:@"uploading_images" fallback:@"Uploading images..."];

    [overlay addSubview:circleView];
    [overlay addSubview:valueLabel];
    [overlay addSubview:titleLabel];
    [self.view addSubview:overlay];

    self.uploadProgressOverlay = overlay;
    self.uploadCircleProgressView = circleView;
    self.uploadProgressValueLabel = valueLabel;
    self.uploadProgressTitleLabel = titleLabel;

    [NSLayoutConstraint activateConstraints:@[
        [overlay.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [overlay.centerYAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.centerYAnchor constant:-20.0],
        [overlay.widthAnchor constraintEqualToConstant:168.0],
        [overlay.heightAnchor constraintEqualToConstant:176.0],

        [circleView.centerXAnchor constraintEqualToAnchor:overlay.centerXAnchor],
        [circleView.topAnchor constraintEqualToAnchor:overlay.topAnchor constant:18.0],
        [circleView.widthAnchor constraintEqualToConstant:86.0],
        [circleView.heightAnchor constraintEqualToConstant:86.0],

        [valueLabel.centerXAnchor constraintEqualToAnchor:circleView.centerXAnchor],
        [valueLabel.centerYAnchor constraintEqualToAnchor:circleView.centerYAnchor],

        [titleLabel.leadingAnchor constraintEqualToAnchor:overlay.leadingAnchor constant:12.0],
        [titleLabel.trailingAnchor constraintEqualToAnchor:overlay.trailingAnchor constant:-12.0],
        [titleLabel.topAnchor constraintEqualToAnchor:circleView.bottomAnchor constant:14.0]
    ]];
}

- (void)setupModernBackdrop
{
    if (self.backgroundGlowViewTop) {
        return;
    }

    UIView *topGlow = [[UIView alloc] init];
    topGlow.translatesAutoresizingMaskIntoConstraints = NO;
    topGlow.userInteractionEnabled = NO;

    CAGradientLayer *glowGrad = [CAGradientLayer layer];
    glowGrad.colors = @[
        (id)[[UIColor colorWithRed:0.98 green:0.55 blue:0.25 alpha:1.0] colorWithAlphaComponent:0.12].CGColor,
        (id)[[UIColor colorWithRed:0.98 green:0.55 blue:0.25 alpha:1.0] colorWithAlphaComponent:0.0].CGColor
    ];
    glowGrad.startPoint = CGPointMake(0.5, 0.0);
    glowGrad.endPoint = CGPointMake(0.5, 1.0);
    [topGlow.layer addSublayer:glowGrad];

    [self.view insertSubview:topGlow belowSubview:self.scrollView];

    [NSLayoutConstraint activateConstraints:@[
        [topGlow.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [topGlow.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [topGlow.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [topGlow.heightAnchor constraintEqualToConstant:240.0]
    ]];

    self.backgroundGlowViewTop = topGlow;
}

- (void)setupFormHeroHeader
{
    UIColor *accentColor = PPAdFormAccentColor();
    UIColor *primaryTextColor = PPAdFormPrimaryTextColor();

    UIView *heroRoot = [[UIView alloc] init];
    heroRoot.backgroundColor = UIColor.clearColor;
    heroRoot.userInteractionEnabled = NO;

    UIView *cardView = [[UIView alloc] init];
    cardView.translatesAutoresizingMaskIntoConstraints = NO;
    cardView.backgroundColor = [self pp_adSurfaceColor];
    cardView.layer.cornerRadius = 34.0;
    cardView.layer.cornerCurve = kCACornerCurveContinuous;
    cardView.layer.borderWidth = 1.0;
    [cardView pp_setBorderColor:[UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor.whiteColor colorWithAlphaComponent:0.08]
            : [UIColor.whiteColor colorWithAlphaComponent:0.68];
    }]];
    [cardView pp_setShadowColor:[UIColor colorWithWhite:0.0 alpha:1.0]];
    cardView.layer.shadowOpacity = 0.08;
    cardView.layer.shadowRadius = 24.0;
    cardView.layer.shadowOffset = CGSizeMake(0.0, 14.0);
    [heroRoot addSubview:cardView];

    UIView *tintView = [[UIView alloc] init];
    tintView.translatesAutoresizingMaskIntoConstraints = NO;
    tintView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithWhite:0.06 alpha:0.55]
            : [[UIColor colorWithRed:0.99 green:0.96 blue:0.93 alpha:1.0] colorWithAlphaComponent:0.72];
    }];
    tintView.layer.cornerRadius = 34.0;
    tintView.layer.cornerCurve = kCACornerCurveContinuous;
    tintView.layer.masksToBounds = YES;
    [cardView addSubview:tintView];

    UIView *ambientGlow = [[UIView alloc] init];
    ambientGlow.translatesAutoresizingMaskIntoConstraints = NO;
    ambientGlow.backgroundColor = [accentColor colorWithAlphaComponent:0.16];
    ambientGlow.userInteractionEnabled = NO;
    ambientGlow.layer.cornerRadius = 94.0;
    [ambientGlow pp_setShadowColor:[accentColor colorWithAlphaComponent:0.48]];
    ambientGlow.layer.shadowOpacity = 0.16;
    ambientGlow.layer.shadowRadius = 42.0;
    ambientGlow.layer.shadowOffset = CGSizeZero;
    [cardView addSubview:ambientGlow];

    UIView *secondaryGlow = [[UIView alloc] init];
    secondaryGlow.translatesAutoresizingMaskIntoConstraints = NO;
    secondaryGlow.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [accentColor colorWithAlphaComponent:0.08]
            : [UIColor.whiteColor colorWithAlphaComponent:0.38];
    }];
    secondaryGlow.userInteractionEnabled = NO;
    secondaryGlow.layer.cornerRadius = 58.0;
    [secondaryGlow pp_setShadowColor:[UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [accentColor colorWithAlphaComponent:0.12]
            : [UIColor.whiteColor colorWithAlphaComponent:0.44];
    }]];
    secondaryGlow.layer.shadowOpacity = 0.18;
    secondaryGlow.layer.shadowRadius = 24.0;
    secondaryGlow.layer.shadowOffset = CGSizeZero;
    [cardView addSubview:secondaryGlow];

    UIView *accentBar = [[UIView alloc] init];
    accentBar.translatesAutoresizingMaskIntoConstraints = NO;
    accentBar.backgroundColor = accentColor;
    accentBar.layer.cornerRadius = 3.0;
    [cardView addSubview:accentBar];

    UIView *iconBadge = [[UIView alloc] init];
    iconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    iconBadge.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [AppForgroundColr colorWithAlphaComponent:0.14]
            : [UIColor.whiteColor colorWithAlphaComponent:0.66];
    }];
    iconBadge.layer.cornerRadius = 31.0;
    iconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    iconBadge.layer.borderWidth = 1.0;
    [iconBadge pp_setBorderColor:[accentColor colorWithAlphaComponent:0.18]];
    [iconBadge pp_setShadowColor:[UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [accentColor colorWithAlphaComponent:0.10]
            : [accentColor colorWithAlphaComponent:0.30];
    }]];
    iconBadge.layer.shadowOpacity = 0.16;
    iconBadge.layer.shadowRadius = 18.0;
    iconBadge.layer.shadowOffset = CGSizeMake(0.0, 8.0);
    [cardView addSubview:iconBadge];

    UIImageView *iconFallback = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"square.and.pencil"]];
    iconFallback.translatesAutoresizingMaskIntoConstraints = NO;
    iconFallback.tintColor = accentColor;
    iconFallback.contentMode = UIViewContentModeScaleAspectFit;
    [iconBadge addSubview:iconFallback];

    LOTAnimationView *iconLottie = [[LOTAnimationView alloc] init];
    iconLottie.translatesAutoresizingMaskIntoConstraints = NO;
    iconLottie.contentMode = UIViewContentModeScaleAspectFit;
    iconLottie.loopAnimation = YES;
    iconLottie.alpha = 0.0;
    [iconBadge addSubview:iconLottie];
    [Styling setAnimationNamed:@"Speaker.lottie" toView:iconLottie withSpeed:0.8 loopAnimation:YES autoplay:YES completion:^(BOOL success) {
        if (success) {
            iconFallback.alpha = 0.0;
            [UIView animateWithDuration:0.3 animations:^{
                iconLottie.alpha = 1.0;
            }];
        }
    }];

    UIView *eyebrowPill = [[UIView alloc] init];
    eyebrowPill.translatesAutoresizingMaskIntoConstraints = NO;
    eyebrowPill.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [AppForgroundColr colorWithAlphaComponent:0.08]
            : [UIColor.whiteColor colorWithAlphaComponent:0.74];
    }];
    eyebrowPill.layer.cornerRadius = 14.0;
    eyebrowPill.layer.cornerCurve = kCACornerCurveContinuous;
    eyebrowPill.layer.borderWidth = 1.0;
    [eyebrowPill pp_setBorderColor:[accentColor colorWithAlphaComponent:0.10]];
    eyebrowPill.layer.masksToBounds = YES;
    [cardView addSubview:eyebrowPill];

    UILabel *eyebrowLabel = [[UILabel alloc] init];
    eyebrowLabel.translatesAutoresizingMaskIntoConstraints = NO;
    eyebrowLabel.font = [GM boldFontWithSize:11.0] ?: [UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold];
    eyebrowLabel.textColor = [accentColor colorWithAlphaComponent:0.92];
    eyebrowLabel.textAlignment = Language.alignmentForCurrentLanguage;
    [eyebrowPill addSubview:eyebrowLabel];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.font = [GM boldFontWithSize:30.0] ?: [UIFont systemFontOfSize:30.0 weight:UIFontWeightBold];
    titleLabel.textColor = primaryTextColor;
    titleLabel.numberOfLines = 2;
    titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    [cardView addSubview:titleLabel];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.font = [GM MidFontWithSize:14.0] ?: [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
    subtitleLabel.textColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.90];
    subtitleLabel.numberOfLines = 3;
    subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    [cardView addSubview:subtitleLabel];

    UILabel *metaLabel = [[UILabel alloc] init];
    metaLabel.translatesAutoresizingMaskIntoConstraints = NO;
    metaLabel.font = [GM MidFontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
    metaLabel.textColor = [accentColor colorWithAlphaComponent:0.92];
    metaLabel.numberOfLines = 2;
    metaLabel.textAlignment = Language.alignmentForCurrentLanguage;
    metaLabel.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [AppForgroundColr colorWithAlphaComponent:0.10]
            : [UIColor.whiteColor colorWithAlphaComponent:0.78];
    }];
    metaLabel.layer.cornerRadius = 17.0;
    metaLabel.layer.cornerCurve = kCACornerCurveContinuous;
    metaLabel.layer.borderWidth = 1.0;
    [metaLabel pp_setBorderColor:[accentColor colorWithAlphaComponent:0.10]];
    metaLabel.layer.masksToBounds = YES;
    [cardView addSubview:metaLabel];

    [NSLayoutConstraint activateConstraints:@[
        [cardView.topAnchor constraintEqualToAnchor:heroRoot.topAnchor constant:10.0],
        [cardView.leadingAnchor constraintEqualToAnchor:heroRoot.leadingAnchor constant:20.0],
        [cardView.trailingAnchor constraintEqualToAnchor:heroRoot.trailingAnchor constant:-20.0],
        [cardView.bottomAnchor constraintEqualToAnchor:heroRoot.bottomAnchor constant:-14.0],

        [tintView.topAnchor constraintEqualToAnchor:cardView.topAnchor],
        [tintView.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor],
        [tintView.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor],
        [tintView.bottomAnchor constraintEqualToAnchor:cardView.bottomAnchor],

        [ambientGlow.widthAnchor constraintEqualToConstant:188.0],
        [ambientGlow.heightAnchor constraintEqualToConstant:188.0],
        [ambientGlow.topAnchor constraintEqualToAnchor:cardView.topAnchor constant:-82.0],
        [ambientGlow.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor constant:82.0],

        [secondaryGlow.widthAnchor constraintEqualToConstant:116.0],
        [secondaryGlow.heightAnchor constraintEqualToConstant:116.0],
        [secondaryGlow.bottomAnchor constraintEqualToAnchor:cardView.bottomAnchor constant:42.0],
        [secondaryGlow.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:-34.0],

        [accentBar.topAnchor constraintEqualToAnchor:cardView.topAnchor constant:22.0],
        [accentBar.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:24.0],
        [accentBar.widthAnchor constraintEqualToConstant:72.0],
        [accentBar.heightAnchor constraintEqualToConstant:6.0],

        [iconBadge.topAnchor constraintEqualToAnchor:cardView.topAnchor constant:24.0],
        [iconBadge.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor constant:-24.0],
        [iconBadge.widthAnchor constraintEqualToConstant:62.0],
        [iconBadge.heightAnchor constraintEqualToConstant:62.0],

        [iconFallback.centerXAnchor constraintEqualToAnchor:iconBadge.centerXAnchor],
        [iconFallback.centerYAnchor constraintEqualToAnchor:iconBadge.centerYAnchor],
        [iconFallback.widthAnchor constraintEqualToConstant:28.0],
        [iconFallback.heightAnchor constraintEqualToConstant:28.0],

        [iconLottie.centerXAnchor constraintEqualToAnchor:iconBadge.centerXAnchor],
        [iconLottie.centerYAnchor constraintEqualToAnchor:iconBadge.centerYAnchor],
        [iconLottie.widthAnchor constraintEqualToConstant:88.0],
        [iconLottie.heightAnchor constraintEqualToConstant:88.0],

        [eyebrowPill.topAnchor constraintEqualToAnchor:accentBar.bottomAnchor constant:16.0],
        [eyebrowPill.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:24.0],
        [eyebrowPill.trailingAnchor constraintLessThanOrEqualToAnchor:iconBadge.leadingAnchor constant:-16.0],
        [eyebrowPill.heightAnchor constraintGreaterThanOrEqualToConstant:28.0],

        [eyebrowLabel.topAnchor constraintEqualToAnchor:eyebrowPill.topAnchor constant:6.0],
        [eyebrowLabel.leadingAnchor constraintEqualToAnchor:eyebrowPill.leadingAnchor constant:12.0],
        [eyebrowLabel.trailingAnchor constraintEqualToAnchor:eyebrowPill.trailingAnchor constant:-12.0],
        [eyebrowLabel.bottomAnchor constraintEqualToAnchor:eyebrowPill.bottomAnchor constant:-6.0],

        [titleLabel.topAnchor constraintEqualToAnchor:eyebrowPill.bottomAnchor constant:18.0],
        [titleLabel.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:24.0],
        [titleLabel.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor constant:-24.0],

        [subtitleLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:12.0],
        [subtitleLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [subtitleLabel.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],

        [metaLabel.topAnchor constraintEqualToAnchor:subtitleLabel.bottomAnchor constant:18.0],
        [metaLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [metaLabel.trailingAnchor constraintLessThanOrEqualToAnchor:titleLabel.trailingAnchor],
        [metaLabel.bottomAnchor constraintEqualToAnchor:cardView.bottomAnchor constant:-24.0],
        [metaLabel.heightAnchor constraintGreaterThanOrEqualToConstant:34.0]
    ]];

    self.formHeroContainerView = heroRoot;
    self.formHeroCardView = cardView;
    self.formHeroEyebrowLabel = eyebrowLabel;
    self.formHeroTitleLabel = titleLabel;
    self.formHeroSubtitleLabel = subtitleLabel;
    self.formHeroMetaLabel = metaLabel;

    heroRoot.frame = CGRectMake(0.0, 0.0, CGRectGetWidth(self.view.bounds), 252.0);
    // Hero is now managed by contentStack in pp_rebuildFormFields
}

- (void)pp_refreshFormHeroContent
{
    NSString *eyebrow = (self.mode == AdEditorModeEdit)
        ? [self pp_localizedStringForKey:@"editing_mode" fallback:@"Editing mode"]
        : [self pp_localizedStringForKey:@"new_listing" fallback:@"New listing"];
    NSString *title = (self.mode == AdEditorModeEdit)
        ? [self pp_localizedStringForKey:@"EditAdTitle" fallback:@"Refine your listing"]
        : [self pp_localizedStringForKey:@"PostAdTitle" fallback:@"Create a polished ad"];

    NSString *kindName = [self pp_localizedKindDisplayName:(self.selectedMainKind ?: self.selectedKind)];
    NSString *subtitle = kindName.length > 0
        ? [NSString stringWithFormat:@"%@%@", kindName, [self pp_localizedStringForKey:@"compose_listing_kind_suffix" fallback:@" listing details and standout visuals come next."]]
        : [self pp_localizedStringForKey:@"compose_listing_hint" fallback:@"Lead with the right details, then add a strong photo set."];

    NSString *imageText =
        [NSString stringWithFormat:@"%@ %ld/%ld",
         [self pp_localizedStringForKey:@"photos" fallback:@"Photos"],
         (long)[self safeMediaOutputCount],
         (long)self.imageCollection.maxImageCount];
    NSString *stateText = self.isPrefillInProgress
        ? [self pp_localizedStringForKey:@"loading_images" fallback:@"Loading images..."]
        : (self.isSubmittingAd
           ? [self pp_localizedStringForKey:@"uploading_images" fallback:@"Uploading images..."]
           : ((self.mode == AdEditorModeEdit)
              ? [self pp_localizedStringForKey:@"ready_to_update" fallback:@"Ready to update"]
              : [self pp_localizedStringForKey:@"draft_ready" fallback:@"Draft ready"]));

    self.formHeroEyebrowLabel.text = eyebrow;
    self.formHeroTitleLabel.text = title;
    self.formHeroSubtitleLabel.text = subtitle;
    self.formHeroMetaLabel.text = [NSString stringWithFormat:@"  %@  •  %@  ", imageText, stateText];
    [self pp_updateFormHeroHeaderLayoutIfNeeded];
}

- (CGFloat)pp_formHeroHeaderHeightForWidth:(CGFloat)width
{
    if (width <= 0.0) {
        return 252.0;
    }

    if (width < 350.0) {
        return 274.0;
    }

    if (width < 390.0) {
        return 262.0;
    }

    return 252.0;
}

- (NSString *)pp_authenticatedFirebaseUID
{
    return PPSafeString([FIRAuth auth].currentUser.uid);
}

- (NSString *)pp_submitOwnerID
{
    NSString *authUID = [self pp_authenticatedFirebaseUID];
    if (authUID.length > 0) {
        return authUID;
    }
    return PPSafeString(UserManager.sharedManager.currentUser.ID);
}

- (BOOL)pp_ensureAuthenticatedSessionForSubmit
{
    if ([self pp_authenticatedFirebaseUID].length > 0) {
        return YES;
    }

    NSString *title = [self pp_localizedStringForKey:@"sign_in_required"
                                             fallback:@"Sign in required"];
    NSString *subtitle =
        [self pp_localizedStringForKey:@"ad_submit_session_required"
                              fallback:@"Please sign in again before posting your ad."];
    [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
    return NO;
}

- (NSString *)pp_storagePathForAdID:(NSString *)adID index:(NSInteger)index
{
    NSString *fileName = [self pp_storageFileNameForAdID:adID index:index];
    return [NSString stringWithFormat:@"pet_ads/%@", fileName];
}

- (NSString *)pp_userFacingSubmitMessageForError:(NSError * _Nullable)error
                                        fallback:(NSString *)fallback
{
    if (![error isKindOfClass:NSError.class]) {
        return fallback;
    }

    if ([error.domain isEqualToString:PPAddNewAdUploadErrorDomain]) {
        return [self pp_localizedStringForKey:@"ad_upload_failed_retry"
                                     fallback:@"We couldn't upload your ad photos right now. Please try again."];
    }

    if ([error.domain isEqualToString:FIRStorageErrorCodeDomain]) {
        if (error.code == FIRStorageErrorCodeUnauthenticated) {
            return [self pp_localizedStringForKey:@"ad_submit_session_required"
                                         fallback:@"Please sign in again before posting your ad."];
        }

        if (error.code == FIRStorageErrorCodeUnauthorized) {
            return [self pp_localizedStringForKey:@"ad_upload_failed_retry"
                                         fallback:@"We couldn't upload your ad photos right now. Please try again."];
        }
    }

    if ([error.domain isEqualToString:FIRFirestoreErrorDomain] &&
        error.code == FIRFirestoreErrorCodePermissionDenied) {
        return [self pp_localizedStringForKey:@"ad_save_failed_retry"
                                     fallback:@"We couldn't save your ad right now. Please try again."];
    }

    NSString *lowerDescription = [[error.localizedDescription ?: @"" lowercaseString] copy];
    if ([lowerDescription containsString:@"permission"] ||
        [lowerDescription containsString:@"unauthorized"]) {
        return [self pp_localizedStringForKey:@"ad_upload_failed_retry"
                                     fallback:@"We couldn't upload your ad photos right now. Please try again."];
    }

    if ([lowerDescription containsString:@"unauthenticated"] ||
        [lowerDescription containsString:@"sign in"]) {
        return [self pp_localizedStringForKey:@"ad_submit_session_required"
                                     fallback:@"Please sign in again before posting your ad."];
    }

    return error.localizedDescription.length ? error.localizedDescription : fallback;
}

- (void)pp_setCircularUploadProgressVisible:(BOOL)visible
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (visible) {
            self.uploadProgressTitleLabel.text = [self pp_localizedStringForKey:@"uploading_images" fallback:@"Uploading images..."];
            self.uploadCircleProgressView.progress = 0.0;
            [self pp_updateCircularUploadProgress:0.0];
            [self.view bringSubviewToFront:self.uploadProgressOverlay];
        }
        self.uploadProgressOverlay.hidden = !visible;
    });
}

- (void)pp_updateCircularUploadProgress:(CGFloat)progress
{
    CGFloat clampedProgress = MIN(1.0, MAX(0.0, progress));
    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    formatter.numberStyle = NSNumberFormatterPercentStyle;
    formatter.maximumFractionDigits = 0;
    formatter.locale = [NSLocale localeWithLocaleIdentifier:(Language.isRTL ? @"ar" : @"en")];
    NSString *percentText = [formatter stringFromNumber:@(clampedProgress)]
        ?: [NSString stringWithFormat:@"%ld%%", (long)lrint(clampedProgress * 100.0)];
    dispatch_async(dispatch_get_main_queue(), ^{
        self.uploadCircleProgressView.progress = clampedProgress;
        self.uploadProgressValueLabel.text = percentText;
    });
}

- (void)setPrefillLoadingVisible:(BOOL)visible
{
    dispatch_async(dispatch_get_main_queue(), ^{
        self.prefillLoadingView.hidden = !visible;
        if (visible) {
            [self.prefillLoadingSpinner startAnimating];
        } else {
            [self.prefillLoadingSpinner stopAnimating];
        }
    });
}

- (void)openImagePreviewAtIndex:(NSInteger)index
{
    NSArray<UIImage *> *images = [self safeMediaOutputArray];
    if (images.count == 0 || index < 0 || index >= images.count) return;

    self.photoBrowserBridge.useArabic = Language.isRTL;
    [self.photoBrowserBridge showBrowserFrom:self
                                      images:images
                                  startIndex:index];
}

#pragma mark - PPImageCollectionDelegate

- (void)imageCollection:(PPImageCollection *)collection didUpdateImages:(NSArray<UIImage *> *)images {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self imageCollection:collection didUpdateImages:images];
        });
        return;
    }

    NSLog(@"[PPImages] Updated images count=%ld", (long)images.count);
    if (!self.isHydratingFormData && !self.isHydratingMedia && !self.isPrefillInProgress) {
        self.hasUserModifiedForm = YES;
    }
    if (self.mode == AdEditorModeEdit && !self.isPrefillInProgress && !self.isHydratingMedia) {
        self.didMutateMediaAfterPrefill = YES;
    }
    [self pp_refreshMediaLocalizedText];
    [self pp_reloadMediaUI];
}

- (void)imageCollection:(PPImageCollection *)collection
         didSelectImage:(nonnull UIImage *)selectedImage
                AtIndex:(NSInteger)index
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.presentedViewController) {
            return;
        }

        UIView *anchorView = collection.collectionView ?: self.imageCollection;

        NSString *previewTitle = [self pp_localizedStringForKey:@"preview" fallback:@"Preview"];
        NSString *editTitle = [self pp_localizedStringForKey:@"edit" fallback:@"Edit"];
        NSArray<NSString *> *titles = @[previewTitle, editTitle];
        NSArray<UIImage *> *icons = @[
            [UIImage systemImageNamed:@"eye"],
            [UIImage systemImageNamed:@"slider.horizontal.3"]
        ];

        __weak typeof(self) weakSelf = self;
        [PPMenuHelper presentActionSheetFromViewController:self
                                                sourceView:anchorView
                                                    titles:titles
                                                    images:icons
                                              destructive:nil
                                                  handler:^(NSInteger menuIndex, NSString *title) {
            if (menuIndex == 0) {
                [weakSelf openImagePreviewAtIndex:index];
            } else if (menuIndex == 1) {
                [collection presentEditorForImageAtIndex:index fromViewController:weakSelf];
            }
        }];
    });
}

- (void)imageCollectionDidRequestAddImage:(PPImageCollection *)collection {
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([self safeMediaOutputCount] >= collection.maxImageCount) {
            NSString *title = [self pp_localizedStringForKey:@"max_images_reached"
                                                     fallback:@"Maximum images reached"];
            NSString *subtitle = [NSString stringWithFormat:@"%@ %ld",
                                  [self pp_localizedStringForKey:@"max_images_hint" fallback:@"You can upload up to"],
                                  (long)collection.maxImageCount];
            [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
            return;
        }
        [collection presentPickerFromViewController:self];
    });
}

#pragma mark - Prefill for Editing

- (void)pp_finishPrefillFlow
{
    dispatch_async(dispatch_get_main_queue(), ^{
        self.isPrefillInProgress = NO;
        [self pp_setMediaLoadingVisible:NO textKey:@"loading_images" fallback:@"Loading images..."];
        self.imageCollection.userInteractionEnabled = !self.isSubmittingAd;
        [self pp_updateStudioReadinessRadarAnimated:YES];
    });
}

- (void)prefillPhotosForEdit
{
    self.isPrefillInProgress = YES;
    [self pp_setSubmitEnabled:NO];
    [self pp_setMediaLoadingVisible:YES textKey:@"loading_images" fallback:@"Loading images..."];

    NSArray<NSDictionary *> *mediaMetadata = [self.adModel.imageItemsRaw isKindOfClass:NSArray.class] ? self.adModel.imageItemsRaw : @[];
    if (mediaMetadata.count == 0 && self.adModel.imageItems.count > 0) {
        NSMutableArray<NSDictionary *> *legacyItems = [NSMutableArray arrayWithCapacity:self.adModel.imageItems.count];
        for (PetImageItem *item in self.adModel.imageItems) {
            NSDictionary *dict = [item toDictionary];
            if (dict) {
                [legacyItems addObject:dict];
            }
        }
        mediaMetadata = legacyItems.copy;
    }

    if (mediaMetadata.count == 0) {
        [self pp_finishPrefillFlow];
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        self.imageCollection.userInteractionEnabled = NO;
    });

    [self.imageCollection preloadMediaMetadata:mediaMetadata completion:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            NSLog(@"Prefilled %ld media item(s) for editing", (long)mediaMetadata.count);
            [self pp_reloadMediaUI];
            [self pp_refreshMediaLocalizedText];
        });
        [self pp_finishPrefillFlow];
    }];
}

#pragma mark - Upload Handling (Fixed)

- (NSError *)pp_uploadErrorWithCode:(NSInteger)code description:(NSString *)description
{
    NSString *message = description.length ? description : @"Image upload failed.";
    return [NSError errorWithDomain:PPAddNewAdUploadErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

- (void)pp_cleanupFailedCreatedAd:(PetAd *)ad
                    originalError:(NSError *)error
{
    if (ad.adID.length == 0) {
        [self pp_handleSubmitFailure:error];
        return;
    }

    [[PetAdManager sharedManager] deletePetAd:ad completion:^(NSError *cleanupError) {
        if (cleanupError) {
            NSLog(@"⚠️ [CreateAd] Failed to rollback ad %@ after submit error: %@",
                  ad.adID,
                  cleanupError.localizedDescription ?: @"Unknown cleanup error");
        }
        [self pp_handleSubmitFailure:error];
    }];
}

- (BOOL)pp_validateCreateHasAtLeastOneImage
{
    if ([self safeMediaOutputCount] > 0) {
        return YES;
    }

    NSString *title = [self pp_localizedStringForKey:@"add_images_required"
                                             fallback:@"Add at least one image"];
    NSString *subtitle = [self pp_localizedStringForKey:@"add_images_required_desc"
                                                fallback:@"Please add at least one image before posting your ad."];
    [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
    return NO;
}

- (UIImage *)pp_normalizedImageForUpload:(UIImage *)image
{
    if (!image) return nil;
    if (image.size.width <= 0.0 || image.size.height <= 0.0) return nil;

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.opaque = NO;
    format.scale = image.scale > 0 ? image.scale : UIScreen.mainScreen.scale;

    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:image.size format:format];
    UIImage *normalized = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull rendererContext) {
        [image drawInRect:CGRectMake(0, 0, image.size.width, image.size.height)];
    }];
    return normalized ?: image;
}

- (void)uploadUIImages:(NSArray<UIImage *> *)images
                 forAd:(PetAd *)ad
            completion:(void (^)(PetAd *_Nullable updatedAd, NSError *_Nullable error))completion
{
    NSLog(@"🟢 [uploadUIImages] START | adID=%@ | images=%lu",
          ad.adID, (unsigned long)images.count);

    if (ad.adID.length == 0) {
        if (completion) completion(nil, [self pp_uploadErrorWithCode:400 description:@"Missing adID for image upload."]);
        return;
    }

    if (images.count == 0) {
        NSLog(@"⚠️ [uploadUIImages] No images, returning immediately");
        ad.imageItems = @[];
        self.finalImageItems = @[];
        if (completion) completion(ad, nil);
        return;
    }

    NSMutableArray<UIImage *> *normalizedImages = [NSMutableArray arrayWithCapacity:images.count];
    for (NSInteger idx = 0; idx < images.count; idx++) {
        UIImage *normalized = [self pp_normalizedImageForUpload:images[idx]];
        if (!normalized) {
            if (completion) completion(nil, [self pp_uploadErrorWithCode:401
                                                             description:[NSString stringWithFormat:@"Failed to prepare image at index %ld.", (long)idx]]);
            return;
        }
        [normalizedImages addObject:normalized];
    }

    FIRStorage *storage = [FIRStorage storage];
    FIRStorageReference *rootRef = storage.reference;

    dispatch_group_t group = dispatch_group_create();
    NSMutableArray *items = [NSMutableArray arrayWithCapacity:normalizedImages.count];
    dispatch_queue_t stateQueue = dispatch_queue_create("com.purepets.addnewad.upload", DISPATCH_QUEUE_SERIAL);
    __block NSMutableDictionary<NSNumber *, NSNumber *> *progressByIndex = [NSMutableDictionary dictionaryWithCapacity:normalizedImages.count];
    __block NSError *firstError = nil;

    for (NSInteger i = 0; i < normalizedImages.count; i++) {
        [items addObject:[NSNull null]];
        progressByIndex[@(i)] = @(0.0);
    }
    [self pp_updateCircularUploadProgress:0.0];

    for (NSInteger idx = 0; idx < normalizedImages.count; idx++) {

        UIImage *img = normalizedImages[idx];
        if (!img) {
            NSLog(@"❌ [uploadUIImages] Image at index %ld is nil", (long)idx);
            dispatch_sync(stateQueue, ^{
                if (!firstError) {
                    firstError = [self pp_uploadErrorWithCode:402
                                                   description:[NSString stringWithFormat:@"Image at index %ld is empty.", (long)idx]];
                }
            });
            continue;
        }

        NSLog(@"⬆️ [uploadUIImages] Uploading image %ld/%lu",
              (long)(idx + 1), (unsigned long)normalizedImages.count);

        dispatch_group_enter(group);

        NSData *data = UIImageJPEGRepresentation(img, 0.75);
        if (!data) {
            NSLog(@"❌ [uploadUIImages] Failed to encode image at index %ld", (long)idx);
            dispatch_sync(stateQueue, ^{
                if (!firstError) {
                    firstError = [self pp_uploadErrorWithCode:403
                                                   description:[NSString stringWithFormat:@"Failed to encode image at index %ld.", (long)idx]];
                }
            });
            dispatch_group_leave(group);
            continue;
        }

        NSString *storagePath = [self pp_storagePathForAdID:ad.adID index:idx];
        FIRStorageMetadata *metadata = [[FIRStorageMetadata alloc] init];
        metadata.contentType = @"image/jpeg";
        metadata.customMetadata = @{
            @"uploaded_by": [self pp_submitOwnerID] ?: @"",
            @"entity_type": @"ads",
            @"entity_id": ad.adID ?: @""
        };

        FIRStorageReference *ref =
        [rootRef child:storagePath];

        FIRStorageUploadTask *uploadTask =
            [ref putData:data metadata:metadata completion:^(FIRStorageMetadata *meta, NSError *error) {

            if (error) {
                NSLog(@"❌ [uploadUIImages] Upload failed idx=%ld | %@",
                      (long)idx, error.localizedDescription);
                dispatch_sync(stateQueue, ^{
                    if (!firstError) {
                        firstError = error;
                    }
                    progressByIndex[@(idx)] = @(1.0);
                });
                __block CGFloat overallProgress = 0.0;
                dispatch_sync(stateQueue, ^{
                    double total = 0.0;
                    for (NSNumber *value in progressByIndex.allValues) {
                        total += value.doubleValue;
                    }
                    overallProgress = (CGFloat)(total / (double)normalizedImages.count);
                });
                [self pp_updateCircularUploadProgress:overallProgress];
                dispatch_group_leave(group);
                return;
            }

            NSLog(@"✅ [uploadUIImages] Upload success idx=%ld", (long)idx);

            [ref downloadURLWithCompletion:^(NSURL *url, NSError *error2) {

                if (!url) {
                    NSLog(@"❌ [uploadUIImages] URL fetch failed idx=%ld | %@",
                          (long)idx, error2.localizedDescription);
                    dispatch_sync(stateQueue, ^{
                        if (!firstError) {
                            firstError = error2 ?: [self pp_uploadErrorWithCode:404 description:@"Failed to fetch uploaded image URL."];
                        }
                    });
                    dispatch_group_leave(group);
                    return;
                }

                NSLog(@"🔗 [uploadUIImages] Got download URL idx=%ld", (long)idx);

                // 🔥 BlurHash generation happens HERE
                [PPBlurHashGenerator generateBlurHashFromImage:img
                                                     completion:^(NSString *hash) {

                    NSLog(@"🎨 [uploadUIImages] BlurHash generated idx=%ld | %@",
                          (long)idx, hash.length > 0 ? @"YES" : @"NO");

                    PetImageItem *item =
                    [PetImageItem itemWithURL:url.absoluteString
                                        width:img.size.width
                                       height:img.size.height
                                     blurHash:hash];

                    dispatch_sync(stateQueue, ^{
                        items[idx] = item ?: [NSNull null];
                        progressByIndex[@(idx)] = @(1.0);
                    });

                    __block CGFloat overallProgress = 0.0;
                    dispatch_sync(stateQueue, ^{
                        double total = 0.0;
                        for (NSNumber *value in progressByIndex.allValues) {
                            total += value.doubleValue;
                        }
                        overallProgress = (CGFloat)(total / (double)normalizedImages.count);
                    });
                    [self pp_updateCircularUploadProgress:overallProgress];

                    NSLog(@"📦 [uploadUIImages] ImageItem ready idx=%ld", (long)idx);

                    dispatch_group_leave(group);
                }];
            }];
        }];

        [uploadTask observeStatus:FIRStorageTaskStatusProgress handler:^(FIRStorageTaskSnapshot *snapshot) {
            NSProgress *taskProgress = snapshot.progress;
            if (!taskProgress) {
                return;
            }
            double current = 0.0;
            if (taskProgress.totalUnitCount > 0) {
                current = (double)taskProgress.completedUnitCount / (double)taskProgress.totalUnitCount;
            }
            current = MIN(1.0, MAX(0.0, current));

            __block CGFloat overallProgress = 0.0;
            dispatch_sync(stateQueue, ^{
                progressByIndex[@(idx)] = @(current);
                double total = 0.0;
                for (NSNumber *value in progressByIndex.allValues) {
                    total += value.doubleValue;
                }
                overallProgress = (CGFloat)(total / (double)normalizedImages.count);
            });
            [self pp_updateCircularUploadProgress:overallProgress];
        }];
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{

        NSMutableArray<PetImageItem *> *finalItems = [NSMutableArray array];
        for (id obj in [items copy]) {
            if ([obj isKindOfClass:PetImageItem.class]) {
                [finalItems addObject:obj];
            }
        }

        NSLog(@"🏁 [uploadUIImages] FINISHED | validItems=%lu",
              (unsigned long)finalItems.count);

        if (firstError) {
            if (completion) completion(nil, firstError);
            return;
        }

        if (finalItems.count != normalizedImages.count) {
            if (completion) completion(nil, [self pp_uploadErrorWithCode:405
                                                             description:@"Not all images were uploaded successfully."]);
            return;
        }

        // 🔑 SINGLE SOURCE OF TRUTH
        self.finalImageItems = finalItems;
        ad.imageItems = finalItems;
        [self pp_reloadMediaUI];
        [self pp_updateCircularUploadProgress:1.0];

        NSLog(@"🧠 [uploadUIImages] Assigned imageItems to adID=%@",
              ad.adID);

        // ✅ Upload finished — images are now on the model
        if (completion) completion(ad, nil);
    });
}

- (NSString *)pp_storageFileNameForAdID:(NSString *)adID index:(NSInteger)index
{
    NSString *safeAdID = adID.length ? adID : @"ad";
    NSString *token = [NSUUID.UUID.UUIDString lowercaseString];
    return [NSString stringWithFormat:@"%@_%03ld_%@.jpg", safeAdID, (long)index, token];
}

#pragma mark - Cleanup

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    BOOL exiting = self.isMovingFromParentViewController || self.isBeingDismissed || self.navigationController.isBeingDismissed;
    if (exiting) {
        [self.navigationController setNavigationBarHidden:NO animated:animated];
        [self pp_setPremiumTabDockHidden:NO animated:animated];
    }
    NSLog(@"[PPImages] viewWillDisappear - preserving media state");
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
}

- (NSString *)draftStorageKey
{
    NSString *currentUserID = PPSafeString(UserManager.sharedManager.currentUser.ID);
    if (self.mode == AdEditorModeEdit && self.editingAd.adID.length) {
        return [NSString stringWithFormat:@"%@.edit.%@.%@",
                PPAddNewAdDraftDefaultsPrefix,
                self.editingAd.adID,
                currentUserID];
    }

    NSInteger kindID = self.selectedMainKind.ID > 0 ? self.selectedMainKind.ID : self.selectedKind.ID;
    return [NSString stringWithFormat:@"%@.create.%ld.%@",
            PPAddNewAdDraftDefaultsPrefix,
            (long)kindID,
            currentUserID];
}

- (NSString *)draftDirectoryPath
{
    NSString *draftID = [[[self draftStorageKey]
                          stringByReplacingOccurrencesOfString:@"." withString:@"_"]
                         stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:@"pp_form_drafts"];
    return [root stringByAppendingPathComponent:draftID];
}

- (BOOL)hasSavedDraft
{
    return [[[NSUserDefaults standardUserDefaults] objectForKey:[self draftStorageKey]] isKindOfClass:NSDictionary.class];
}

- (NSData *)archivedDraftDataForObject:(id)object
{
    if (!object) return nil;

    if (@available(iOS 11.0, *)) {
        return [NSKeyedArchiver archivedDataWithRootObject:object
                                     requiringSecureCoding:NO
                                                     error:nil];
    }

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [NSKeyedArchiver archivedDataWithRootObject:object];
#pragma clang diagnostic pop
}

- (id)unarchivedDraftObjectFromData:(NSData *)data
{
    if (![data isKindOfClass:NSData.class] || data.length == 0) return nil;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [NSKeyedUnarchiver unarchiveObjectWithData:data];
#pragma clang diagnostic pop
}

- (NSDictionary *)draftFormDataSnapshot
{
    NSMutableDictionary *snapshot = [NSMutableDictionary dictionary];

    NSString *title = [PPSafeString([self fieldForTag:@"adTitle"].value) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (title.length) {
        snapshot[@"adTitle"] = title;
    }

    MainKindsModel *mainKind = self.selectedMainKind;
    if (!mainKind && [[self fieldForTag:kcategory].value isKindOfClass:MainKindsModel.class]) {
        mainKind = (MainKindsModel *)[self fieldForTag:kcategory].value;
    }
    if (!mainKind) {
        mainKind = self.selectedKind;
    }
    if (mainKind.ID > 0) {
        snapshot[@"categoryID"] = @(mainKind.ID);
    }

    SubKindModel *subKind = [[self fieldForTag:ksubcategory].value isKindOfClass:SubKindModel.class]
        ? (SubKindModel *)[self fieldForTag:ksubcategory].value
        : nil;
    if (subKind.ID > 0) {
        snapshot[@"subcategoryID"] = @(subKind.ID);
    }

    PPAdGenderOption *genderOption = [self pp_genderOptionFromValue:[self fieldForTag:@"isFemale"].value];
    if (genderOption.storageValue.length > 0) {
        snapshot[PPAdGenderDraftKey] = genderOption.storageValue;
        if ([genderOption.storageValue isEqualToString:PPAdGenderValueFemale] ||
            [genderOption.storageValue isEqualToString:PPAdGenderValueMale]) {
            snapshot[@"isFemale"] = @([genderOption.storageValue isEqualToString:PPAdGenderValueFemale]);
        }
    }

    if ([[self fieldForTag:kpetAge].value respondsToSelector:@selector(integerValue)]) {
        NSInteger age = [[self fieldForTag:kpetAge].value integerValue];
        if (age > 0) {
            snapshot[@"petAgeMonths"] = @(age);
        }
    }

    NSNumber *snapshotPrice = [GM moneyNumberFromInput:[self fieldForTag:kprice].value];
    if (snapshotPrice.doubleValue > 0.0) {
        snapshot[@"price"] = snapshotPrice;
    }

    NSString *desc = [PPSafeString([self fieldForTag:kdesc].value) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (desc.length) {
        snapshot[@"desc"] = desc;
    }

    NSString *locationName = PPSafeString(self.selectedAdLocationName.length ? self.selectedAdLocationName : [self fieldForTag:kadLocation].value);
    if (locationName.length) {
        snapshot[@"locationName"] = locationName;
    }

    if (self.hasSelectedAdCoordinate && PPIsValidAdCoordinate(self.selectedAdCoordinate)) {
        snapshot[@"latitude"] = @(self.selectedAdCoordinate.latitude);
        snapshot[@"longitude"] = @(self.selectedAdCoordinate.longitude);
    }

    snapshot[PPAddNewAdDraftMediaMutatedKey] = @(self.didMutateMediaAfterPrefill);
    return snapshot.copy;
}

- (NSString *)writeDraftImage:(UIImage *)image
                        named:(NSString *)fileName
                    directory:(NSString *)directory
{
    if (!image || fileName.length == 0 || directory.length == 0) return nil;

    NSData *imageData = UIImageJPEGRepresentation(image, 0.88);
    if (!imageData) {
        imageData = UIImagePNGRepresentation(image);
    }
    if (!imageData) return nil;

    NSString *path = [directory stringByAppendingPathComponent:fileName];
    return [imageData writeToFile:path atomically:YES] ? path : nil;
}

- (NSArray<NSString *> *)writeDraftImages:(NSArray<UIImage *> *)images
                               withPrefix:(NSString *)prefix
                                directory:(NSString *)directory
{
    if (images.count == 0) return @[];

    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    [images enumerateObjectsUsingBlock:^(UIImage *image, NSUInteger idx, BOOL *stop) {
        (void)stop;
        NSString *fileName = [NSString stringWithFormat:@"%@_%lu.jpg",
                              prefix,
                              (unsigned long)idx];
        NSString *path = [self writeDraftImage:image named:fileName directory:directory];
        if (path.length) {
            [paths addObject:path];
        }
    }];

    return paths.copy;
}

- (NSArray<UIImage *> *)imagesFromDraftPaths:(NSArray<NSString *> *)paths
{
    NSMutableArray<UIImage *> *images = [NSMutableArray array];
    for (NSString *path in paths) {
        if (![path isKindOfClass:NSString.class] || path.length == 0) continue;
        UIImage *image = [self pp_downsampledDraftImageAtPath:path maxPixelSize:PPAddNewAdDraftImageMaxPixelSize];
        if (image) {
            [images addObject:image];
        }
    }
    return images.copy;
}

- (UIImage *)pp_downsampledDraftImageAtPath:(NSString *)path
                               maxPixelSize:(CGFloat)maxPixelSize
{
    if (![path isKindOfClass:NSString.class] || path.length == 0) {
        return nil;
    }

    NSURL *fileURL = [NSURL fileURLWithPath:path];
    NSDictionary *sourceOptions = @{
        (NSString *)kCGImageSourceShouldCache : @NO
    };
    CGImageSourceRef source =
        CGImageSourceCreateWithURL((__bridge CFURLRef)fileURL, (__bridge CFDictionaryRef)sourceOptions);
    if (!source) {
        return [UIImage imageWithContentsOfFile:path];
    }

    NSDictionary *thumbnailOptions = @{
        (NSString *)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
        (NSString *)kCGImageSourceCreateThumbnailWithTransform : @YES,
        (NSString *)kCGImageSourceShouldCacheImmediately : @NO,
        (NSString *)kCGImageSourceThumbnailMaxPixelSize : @((NSInteger)MAX(1.0, maxPixelSize))
    };
    CGImageRef thumbnail =
        CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)thumbnailOptions);
    CFRelease(source);

    if (!thumbnail) {
        return [UIImage imageWithContentsOfFile:path];
    }

    UIImage *image =
        [UIImage imageWithCGImage:thumbnail
                            scale:UIScreen.mainScreen.scale
                      orientation:UIImageOrientationUp];
    CGImageRelease(thumbnail);
    return image;
}

- (void)pp_restoreDraftImagesFromPaths:(NSArray<NSString *> *)paths
{
    NSArray<NSString *> *imagePaths =
        [paths isKindOfClass:NSArray.class] ? [paths copy] : @[];

    self.isHydratingMedia = YES;
    [self.imageCollection clearAllImages];

    if (imagePaths.count == 0) {
        self.isHydratingMedia = NO;
        [self pp_setMediaLoadingVisible:NO textKey:@"loading_images" fallback:@"Loading images..."];
        [self pp_refreshFormHeroContent];
        return;
    }

    [self pp_setMediaLoadingVisible:YES textKey:@"loading_images" fallback:@"Loading images..."];

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }

        NSArray<UIImage *> *draftImages = [self imagesFromDraftPaths:imagePaths];
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) {
                return;
            }

            if (draftImages.count > 0) {
                [strongSelf.imageCollection addImages:draftImages];
            }
            strongSelf.isHydratingMedia = NO;
            [strongSelf pp_setMediaLoadingVisible:NO textKey:@"loading_images" fallback:@"Loading images..."];
            [strongSelf pp_refreshStudioMediaThumbnails];
            [strongSelf pp_updateStudioReadinessRadarAnimated:YES];
            [strongSelf pp_refreshFormHeroContent];
        });
    });
}

- (void)clearSavedDraft
{
    [[NSFileManager defaultManager] removeItemAtPath:[self draftDirectoryPath] error:nil];
    NSUserDefaults *prefs = [NSUserDefaults standardUserDefaults];
    [prefs removeObjectForKey:[self draftStorageKey]];
    [prefs synchronize];
}

- (void)saveDraftForLater
{
    NSDictionary *snapshot = [self draftFormDataSnapshot];
    NSData *archivedForm = [self archivedDraftDataForObject:snapshot];
    if (!archivedForm) return;

    NSString *directory = [self draftDirectoryPath];
    NSFileManager *fileManager = [NSFileManager defaultManager];
    [fileManager removeItemAtPath:directory error:nil];
    [fileManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];

    NSArray<NSString *> *imagePaths = [self writeDraftImages:[self.imageCollection allImages]
                                                  withPrefix:@"media"
                                                   directory:directory];

    NSMutableDictionary *payload = [NSMutableDictionary dictionary];
    payload[PPAddNewAdDraftFormDataKey] = archivedForm;
    payload[PPAddNewAdDraftImagePathsKey] = imagePaths ?: @[];

    NSUserDefaults *prefs = [NSUserDefaults standardUserDefaults];
    [prefs setObject:payload.copy forKey:[self draftStorageKey]];
    [prefs synchronize];
}

- (nullable PPAdGenderOption *)pp_genderOptionForStorageValue:(NSString *)storageValue
{
    NSArray<PPAdGenderOption *> *options = [self pp_genderSelectorOptions];
    NSString *normalized = [[PPSafeString(storageValue) lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (normalized.length == 0) return nil;
    for (PPAdGenderOption *option in options) {
        if ([option.storageValue isEqualToString:normalized]) {
            return option;
        }
    }
    return nil;
}

- (nullable PPAdGenderOption *)pp_genderOptionForLegacyFemaleValue:(BOOL)isFemale
{
    return [self pp_genderOptionForStorageValue:(isFemale ? PPAdGenderValueFemale : PPAdGenderValueMale)];
}

- (NSArray<PPAdGenderOption *> *)pp_genderSelectorOptions
{
    return @[
        [PPAdGenderOption optionWithStorageValue:PPAdGenderValueMale
                                  localizedTitle:[self pp_localizedStringForKey:@"Male" fallback:@"Male"]
                                 systemImageName:@"male"],
        [PPAdGenderOption optionWithStorageValue:PPAdGenderValueFemale
                                  localizedTitle:[self pp_localizedStringForKey:@"Female" fallback:@"Female"]
                                 systemImageName:@"female"],
        [PPAdGenderOption optionWithStorageValue:PPAdGenderValueUndefined
                                  localizedTitle:[self pp_localizedStringForKey:@"ad_gender_unspecified" fallback:@"Unspecified"]
                                 systemImageName:@"questionmark.circle"]
    ];
}

- (nullable PPAdGenderOption *)pp_genderOptionFromValue:(id)value
{
    if ([value isKindOfClass:PPAdGenderOption.class]) {
        return value;
    }

    if ([value isKindOfClass:NSNumber.class]) {
        return [self pp_genderOptionForLegacyFemaleValue:[value boolValue]];
    }

    if ([value isKindOfClass:NSString.class]) {
        NSString *normalized =
            [[[PPSafeString(value) lowercaseString] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
                stringByReplacingOccurrencesOfString:@" " withString:@"_"];
        PPAdGenderOption *storageOption = [self pp_genderOptionForStorageValue:normalized];
        if (storageOption) return storageOption;

        NSString *raw = PPSafeString(value);
        for (PPAdGenderOption *option in [self pp_genderSelectorOptions]) {
            if ([raw isEqualToString:option.localizedTitle] ||
                [normalized isEqualToString:[[option.localizedTitle lowercaseString] stringByReplacingOccurrencesOfString:@" " withString:@"_"]]) {
                return option;
            }
        }
    }

    if ([value respondsToSelector:@selector(formDisplayText)]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        NSString *display = [value performSelector:@selector(formDisplayText)];
#pragma clang diagnostic pop
        return [self pp_genderOptionFromValue:display];
    }

    return nil;
}

- (nullable PPAdGenderOption *)pp_genderOptionForAdModel
{
    PPAdGenderOption *stored = [self pp_genderOptionForStorageValue:self.adModel.gender];
    if (stored) return stored;

    if (self.mode == AdEditorModeEdit || self.editingAd) {
        return [self pp_genderOptionForLegacyFemaleValue:self.adModel.isFemale];
    }

    return nil;
}

- (void)pp_applyGenderSelectionToAdModel:(id)value
{
    PPAdGenderOption *option = [self pp_genderOptionFromValue:value];
    if (!option) return;

    self.adModel.gender = option.storageValue;
    if ([option.storageValue isEqualToString:PPAdGenderValueFemale]) {
        self.adModel.isFemale = YES;
    } else {
        self.adModel.isFemale = NO;
    }
    [self pp_syncGenderButtonsState];
    [self pp_updateStudioReadinessRadarAnimated:YES];
}

- (nullable PPAdFormField *)fieldForTag:(NSString *)tag
{
    PPAdFormField *f = [PPAdFormField new];
    f.tag = tag;
    if ([tag isEqualToString:@"adTitle"]) {
        f.value = self.adModel.adTitle;
    } else if ([tag isEqualToString:kcategory]) {
        f.value = self.selectedKind;
    } else if ([tag isEqualToString:ksubcategory]) {
        f.value = [self.selectedKind subKindForID:self.adModel.subcategory];
    } else if ([tag isEqualToString:kpetAge]) {
        f.value = self.adModel.petAgeMonths;
    } else if ([tag isEqualToString:@"isFemale"]) {
        f.value = [self pp_genderOptionForAdModel];
    } else if ([tag isEqualToString:kprice]) {
        f.value = self.adModel.price;
    } else if ([tag isEqualToString:kadLocation]) {
        f.value = self.selectedAdLocationName;
    } else if ([tag isEqualToString:kdesc]) {
        f.value = self.adModel.adDescription;
    }
    return f;
}

- (BOOL)restoreDraftIfNeeded
{
    NSDictionary *payload = [[NSUserDefaults standardUserDefaults] objectForKey:[self draftStorageKey]];
    if (![payload isKindOfClass:NSDictionary.class]) {
        return NO;
    }

    NSDictionary *storedValues = [self unarchivedDraftObjectFromData:payload[PPAddNewAdDraftFormDataKey]];
    if (![storedValues isKindOfClass:NSDictionary.class]) {
        [self clearSavedDraft];
        return NO;
    }

    self.isHydratingFormData = YES;

    NSString *title = PPSafeString(storedValues[@"adTitle"]);
    if (title.length) {
        self.adModel.adTitle = title;
    }

    MainKindsModel *mainKind = self.selectedMainKind;
    NSNumber *mainKindID = storedValues[@"categoryID"];
    if (!mainKind && [mainKindID respondsToSelector:@selector(integerValue)]) {
        mainKind = [MKM mainKindForID:mainKindID.integerValue];
    }

    if (mainKind) {
        self.selectedKind = mainKind;
        self.adModel.category = mainKind.ID;
    }

    NSNumber *subKindID = storedValues[@"subcategoryID"];
    if ([subKindID respondsToSelector:@selector(integerValue)] && self.selectedKind) {
        SubKindModel *subKind = nil;
        for (SubKindModel *candidate in self.selectedKind.SubKindsArray) {
            if (candidate.ID == subKindID.integerValue) {
                subKind = candidate;
                break;
            }
        }
        if (subKind) {
            self.adModel.subcategory = subKind.ID;
        }
    }

    PPAdGenderOption *storedGenderOption = [self pp_genderOptionForStorageValue:storedValues[PPAdGenderDraftKey]];
    if (storedGenderOption) {
        [self pp_applyGenderSelectionToAdModel:storedGenderOption];
    } else if (storedValues[@"isFemale"] != nil) {
        PPAdGenderOption *legacyGenderOption = [self pp_genderOptionForLegacyFemaleValue:[storedValues[@"isFemale"] boolValue]];
        if (legacyGenderOption) {
            [self pp_applyGenderSelectionToAdModel:legacyGenderOption];
        }
    }

    if ([storedValues[@"petAgeMonths"] respondsToSelector:@selector(integerValue)]) {
        self.adModel.petAgeMonths = storedValues[@"petAgeMonths"];
    }

    NSNumber *restoredPrice = [GM moneyNumberFromInput:storedValues[@"price"]];
    if (restoredPrice) {
        self.adModel.price = restoredPrice;
    }

    NSString *desc = PPSafeString(storedValues[@"desc"]);
    if (desc.length) {
        self.adModel.adDescription = desc;
    }

    NSString *locationName = PPSafeString(storedValues[@"locationName"]);
    NSNumber *latitude = storedValues[@"latitude"];
    NSNumber *longitude = storedValues[@"longitude"];
    if (locationName.length) {
        self.selectedAdLocationName = locationName;
        self.adModel.locationName = locationName;
    }
    if ([latitude respondsToSelector:@selector(doubleValue)] &&
        [longitude respondsToSelector:@selector(doubleValue)]) {
        CLLocationCoordinate2D coordinate =
        CLLocationCoordinate2DMake(latitude.doubleValue, longitude.doubleValue);
        if (PPIsValidAdCoordinate(coordinate)) {
            self.selectedAdCoordinate = coordinate;
            self.hasSelectedAdCoordinate = YES;
            self.adModel.latitude = coordinate.latitude;
            self.adModel.longitude = coordinate.longitude;
        }
    }

    self.didMutateMediaAfterPrefill = [storedValues[PPAddNewAdDraftMediaMutatedKey] boolValue];
    self.hasUserModifiedForm = NO;
    self.isHydratingFormData = NO;
    [self pp_restoreDraftImagesFromPaths:payload[PPAddNewAdDraftImagePathsKey]];
    [self pp_rebuildFormFields];
    return YES;
}

- (BOOL)pp_shouldPromptForDraftOptions
{
    return self.hasUserModifiedForm || [self hasSavedDraft];
}

- (void)pp_dismissForm
{
    BOOL isRootOfPresentedNav = (self.navigationController.presentingViewController != nil &&
                                 self.navigationController.viewControllers.firstObject == self);
    if (isRootOfPresentedNav) {
        [self.navigationController dismissViewControllerAnimated:YES completion:nil];
        return;
    }

    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
        return;
    }

    [self.navigationController popViewControllerAnimated:YES];
}

- (void)presentUnsavedChangesPrompt
{
    __weak typeof(self) weakSelf = self;
    [PPAlertHelper showThreeActionConfirmationIn:self
                                           title:[self pp_localizedStringForKey:@"form_draft_prompt_title" fallback:@"Save your progress?"]
                                        subtitle:[self pp_localizedStringForKey:@"form_draft_prompt_message" fallback:@"Save to return later. Exiting without saving deletes any saved draft for this form."]
                                   primaryButton:[self pp_localizedStringForKey:@"form_draft_save_and_close" fallback:@"Save and close"]
                                    primaryStyle:UIAlertActionStyleDefault
                                 secondaryButton:[self pp_localizedStringForKey:@"form_draft_discard" fallback:@"Exit without saving"]
                                  secondaryStyle:UIAlertActionStyleDestructive
                                  tertiaryButton:[self pp_localizedStringForKey:@"form_draft_keep_editing" fallback:@"Keep editing"]
                                   tertiaryStyle:UIAlertActionStyleCancel
                                    primaryBlock:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf saveDraftForLater];
        [strongSelf pp_dismissForm];
    } secondaryBlock:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf clearSavedDraft];
        [strongSelf pp_dismissForm];
    } tertiaryBlock:^{
    }];
}

- (void)pp_handleBackNavigation
{
    if (self.isSubmittingAd) {
        return;
    }

    [self.view endEditing:YES];
    if ([self pp_shouldPromptForDraftOptions]) {
        [self presentUnsavedChangesPrompt];
        return;
    }

    [self pp_dismissForm];
}



























- (void)forceLTRRecursively:(UIView *)view {
    view.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    for (UIView *sub in view.subviews) {
        [self forceLTRRecursively:sub];
    }
}

- (void)pp_updateImageCollectionFooterLayoutIfNeeded
{
    if (!self.imageCollectionFooterContainerView) {
        return;
    }

    CGFloat footerWidth = CGRectGetWidth(self.scrollView.bounds);
    if (footerWidth <= 0.0) {
        footerWidth = CGRectGetWidth(self.view.bounds);
    }
    if (footerWidth <= 0.0) {
        return;
    }

    CGFloat footerHeight = 236.0;
    if (fabs(self.lastAppliedImageCollectionFooterWidth - footerWidth) < 0.5 &&
        fabs(CGRectGetHeight(self.imageCollectionFooterContainerView.frame) - footerHeight) < 0.5) {
        return;
    }

    self.lastAppliedImageCollectionFooterWidth = footerWidth;
    self.imageCollectionFooterContainerView.frame = CGRectMake(0.0, 0.0, footerWidth, footerHeight);
    // Footer is now managed by contentStack in pp_rebuildFormFields
}

- (void)setupImageCollection {
    self.imageCollection =
        [[PPImageCollection alloc] initWithFrame:CGRectZero
                                   maxImageCount:8
                                       useArabic:Language.isRTL];
    self.imageCollection.delegate = self;
    self.imageCollection.allowsEditing = YES;
    self.imageCollection.allowsVideoSelection = PPReusableVideoMediaEnabled();
    self.imageCollection.useArabic = Language.isRTL;
    self.imageCollection.headerContentInsets = UIEdgeInsetsMake(0.0, 16.0, 0.0, 16.0);
    self.imageCollection.backgroundColor = UIColor.clearColor;
    [self pp_refreshMediaLocalizedText];

    self.imageCollection.translatesAutoresizingMaskIntoConstraints = NO;
    self.imageCollection.hidden = YES;
    [self.view addSubview:self.imageCollection];

    [NSLayoutConstraint activateConstraints:@[
        [self.imageCollection.widthAnchor constraintEqualToConstant:1.0],
        [self.imageCollection.heightAnchor constraintEqualToConstant:1.0],
        [self.imageCollection.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.imageCollection.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor]
    ]];
}

- (void)pp_presentAdLocationPicker
{
    LocationPickerViewController *picker = [[LocationPickerViewController alloc] init];
    if (self.hasSelectedAdCoordinate && PPIsValidAdCoordinate(self.selectedAdCoordinate)) {
        picker.initialCoordinate = self.selectedAdCoordinate;
    }
    __weak typeof(self) weakSelf = self;
    void (^applyCoordinate)(CLLocationCoordinate2D, NSString *) =
    ^(CLLocationCoordinate2D coordinate, NSString *title) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !PPIsValidAdCoordinate(coordinate)) {
            return;
        }
        self.selectedAdCoordinate = coordinate;
        self.hasSelectedAdCoordinate = YES;
        self.selectedAdLocationName = PPSafeString(title);
        if (self.selectedAdLocationName.length == 0) {
            self.selectedAdLocationName = [NSString stringWithFormat:@"%.6f, %.6f",
                                           coordinate.latitude, coordinate.longitude];
        }
        self.adModel.latitude = coordinate.latitude;
        self.adModel.longitude = coordinate.longitude;
        self.adModel.locationName = self.selectedAdLocationName;

        [self.listingFormView setValue:(self.selectedAdLocationName.length ? self.selectedAdLocationName : [self pp_localizedStringForKey:@"select_location" fallback:@"Select location on map"]) forIdentifier:kadLocation];
        if (!self.isHydratingFormData) {
            self.hasUserModifiedForm = YES;
        }
        [self pp_updateStudioReadinessRadarAnimated:YES];
    };
    picker.onLocationConfirmed = ^(GMSAddress *gmsAddress) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !gmsAddress) return;

        CLLocationCoordinate2D coordinate = gmsAddress.coordinate;
        if (!PPIsValidAdCoordinate(coordinate)) {
            [PPAlertHelper showErrorIn:self
                                 title:[self pp_localizedStringForKey:@"Location" fallback:@"Location"]
                              subtitle:[self pp_localizedStringForKey:@"location_invalid"
                                                              fallback:@"Please choose a valid location from the map."]];
            return;
        }

        NSString *resolvedTitle = [LocationPickerViewController titleFromAddress:gmsAddress];
        if (resolvedTitle.length == 0 && gmsAddress.country.length > 0) {
            resolvedTitle = gmsAddress.country;
        }
        applyCoordinate(coordinate, resolvedTitle);
    };
    picker.onCoordinateConfirmed = ^(CLLocationCoordinate2D coordinate, NSString *locationTitle) {
        applyCoordinate(coordinate, locationTitle);
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (NSArray<NSString *> *)pp_sectionHeaderContentForSection:(NSInteger)section
{
    if (section == 0) {
        return @[
            [self pp_localizedStringForKey:@"basicInfoSection" fallback:@"Ad basics"],
            [self pp_localizedStringForKey:@"basic_info_subtitle" fallback:@"Choose the title and category details buyers will scan first."]
        ];
    }

    if (section == 1) {
        return @[
            [self pp_localizedStringForKey:@"pet_details_section" fallback:@"Pet details"],
            [self pp_localizedStringForKey:@"pet_details_subtitle" fallback:@"Add the specific facts people compare before they open the ad."]
        ];
    }

    return @[
        [self pp_localizedStringForKey:@"listing_details_section" fallback:@"Listing details"],
        [self pp_localizedStringForKey:@"listing_details_subtitle" fallback:@"Finish the post with price, place, and a sharp description."]
    ];
}

- (UIView *)pp_sectionHeaderViewForTitle:(NSString *)title subtitle:(NSString *)subtitle
{
    UIView *container = [[UIView alloc] init];
    container.backgroundColor = UIColor.clearColor;

    NSString *symbolName = @"doc.text.fill";
    if ([title containsString:@"أساسية"] || [title containsString:@"basics"] || [title containsString:@"Basics"]) {
        symbolName = @"sparkles";
    } else if ([title containsString:@"الحيوان"] || [title containsString:@"Pet"] || [title containsString:@"pet"]) {
        symbolName = @"pawprint.fill";
    } else if ([title containsString:@"تفاصيل"] || [title containsString:@"Listing"] || [title containsString:@"listing"]) {
        symbolName = @"tag.fill";
    }

    UIView *iconBadge = [[UIView alloc] init];
    iconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    iconBadge.backgroundColor = [PPAdFormAccentColor() colorWithAlphaComponent:0.12];
    iconBadge.layer.cornerRadius = 8.0;
    if (@available(iOS 13.0, *)) iconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    [container addSubview:iconBadge];

    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightBold];
    UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbolName withConfiguration:config]];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.tintColor = PPAdFormAccentColor();
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconBadge addSubview:iconView];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.font = [GM boldFontWithSize:16.5] ?: [UIFont systemFontOfSize:16.5 weight:UIFontWeightBold];
    titleLabel.textColor = PPAdFormPrimaryTextColor();
    titleLabel.text = title ?: @"";
    titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    [container addSubview:titleLabel];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.font = [GM MidFontWithSize:12.5] ?: [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    subtitleLabel.textColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.85];
    subtitleLabel.text = subtitle ?: @"";
    subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    subtitleLabel.numberOfLines = 2;
    [container addSubview:subtitleLabel];

    [NSLayoutConstraint activateConstraints:@[
        [iconBadge.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:2.0],
        [iconBadge.topAnchor constraintEqualToAnchor:container.topAnchor constant:12.0],
        [iconBadge.widthAnchor constraintEqualToConstant:28.0],
        [iconBadge.heightAnchor constraintEqualToConstant:28.0],

        [iconView.centerXAnchor constraintEqualToAnchor:iconBadge.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconBadge.centerYAnchor],

        [titleLabel.centerYAnchor constraintEqualToAnchor:iconBadge.centerYAnchor],
        [titleLabel.leadingAnchor constraintEqualToAnchor:iconBadge.trailingAnchor constant:10.0],
        [titleLabel.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-4.0],

        [subtitleLabel.topAnchor constraintEqualToAnchor:iconBadge.bottomAnchor constant:5.0],
        [subtitleLabel.leadingAnchor constraintEqualToAnchor:iconBadge.leadingAnchor constant:2.0],
        [subtitleLabel.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],
        [subtitleLabel.bottomAnchor constraintLessThanOrEqualToAnchor:container.bottomAnchor constant:-6.0]
    ]];

    return container;
}

- (void)pp_animateSelectorTouchForField:(NSString *)tag
{
    PPFormFieldRowView *row = nil;
    if (self.basicFormView.rowsByIdentifier[tag]) {
        row = self.basicFormView.rowsByIdentifier[tag];
    } else if (self.petFormView.rowsByIdentifier[tag]) {
        row = self.petFormView.rowsByIdentifier[tag];
    } else if (self.listingFormView.rowsByIdentifier[tag]) {
        row = self.listingFormView.rowsByIdentifier[tag];
    }
    if (!row) return;

    if (!UIAccessibilityIsReduceMotionEnabled()) {
        UIImpactFeedbackGenerator *feedback =
            [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [feedback prepare];
        [feedback impactOccurred];
    }

    UIView *targetView = row;
    [UIView animateWithDuration:0.09
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        targetView.transform = CGAffineTransformMakeScale(0.985, 0.985);
    } completion:^(BOOL finished) {
        (void)finished;
        [UIView animateWithDuration:0.24
                              delay:0.0
             usingSpringWithDamping:0.86
              initialSpringVelocity:0.28
                            options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                         animations:^{
            targetView.transform = self.selectorSheetFocusActive
                ? CGAffineTransformMakeScale(0.995, 0.995)
                : CGAffineTransformIdentity;
        } completion:nil];
    }];
}

- (void)pp_setSelectorSheetFocusActive:(BOOL)active
                              forField:(NSString *)tag
                              animated:(BOOL)animated
{
    if (self.selectorSheetFocusActive == active && active) {
        return;
    }
    self.selectorSheetFocusActive = active;

    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    PPFormFieldRowView *selectedRow = nil;
    if (tag) {
        if (self.basicFormView.rowsByIdentifier[tag]) {
            selectedRow = self.basicFormView.rowsByIdentifier[tag];
        } else if (self.petFormView.rowsByIdentifier[tag]) {
            selectedRow = self.petFormView.rowsByIdentifier[tag];
        } else if (self.listingFormView.rowsByIdentifier[tag]) {
            selectedRow = self.listingFormView.rowsByIdentifier[tag];
        }
    }

    void (^changes)(void) = ^{
        self.formHeroCardView.alpha = active ? 0.86 : 1.0;
        self.formHeroCardView.transform = (active && !reduceMotion)
            ? CGAffineTransformConcat(CGAffineTransformMakeTranslation(0.0, -5.0),
                                      CGAffineTransformMakeScale(0.982, 0.982))
            : CGAffineTransformIdentity;

        self.formHeroTitleLabel.alpha = active ? 0.88 : 1.0;
        self.formHeroSubtitleLabel.alpha = active ? 0.76 : 1.0;
        self.formHeroMetaLabel.alpha = active ? 0.86 : 1.0;
        self.backgroundGlowViewTop.alpha = active ? 0.68 : 1.0;
        self.backgroundGlowViewBottom.alpha = active ? 0.66 : 1.0;

        NSArray<PPFormEngineView *> *forms = @[self.basicFormView, self.petFormView, self.listingFormView];
        for (PPFormEngineView *form in forms) {
            for (NSString *key in form.rowsByIdentifier) {
                PPFormFieldRowView *row = form.rowsByIdentifier[key];
                BOOL selected = (selectedRow && row == selectedRow);
                row.alpha = active ? (selected ? 1.0 : 0.74) : 1.0;
                if (reduceMotion) {
                    row.transform = CGAffineTransformIdentity;
                } else if (active) {
                    row.transform = selected
                        ? CGAffineTransformMakeScale(0.995, 0.995)
                        : CGAffineTransformMakeTranslation(0.0, -3.0);
                } else {
                    row.transform = CGAffineTransformIdentity;
                }
            }
        }
    };

    if (!animated) {
        changes();
        return;
    }

    if (reduceMotion) {
        [UIView animateWithDuration:0.18
                              delay:0.0
                            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                         animations:changes
                         completion:nil];
        return;
    }

    NSTimeInterval duration = active ? 0.34 : 0.42;
    CGFloat damping = active ? 0.90 : 0.84;
    [UIView animateWithDuration:duration
                          delay:0.0
         usingSpringWithDamping:damping
          initialSpringVelocity:0.22
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:changes
                     completion:nil];
}

- (void)pp_prepareSelectorSheetPresentationForField:(NSString *)tag
{
    [self.view endEditing:YES];
    [self pp_animateSelectorTouchForField:tag];
    [self pp_setSelectorSheetFocusActive:YES forField:tag animated:YES];
}

- (void)pp_restoreSelectorSheetPresentationFocusAnimated:(BOOL)animated
{
    [self pp_setSelectorSheetFocusActive:NO forField:nil animated:animated];
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController
{
    (void)presentationController;
    [self pp_restoreSelectorSheetPresentationFocusAnimated:YES];
}

- (void)pp_presentMainCategoryPickerForConfig:(PPFormFieldConfig *)config {
    NSArray<MainKindsModel *> *options = [MKM visibleMainKindsSnapshot];
    if (options.count == 0) {
        options = [MKM.MainKindsArray copy];
    }
    if (options.count == 0) {
        __weak typeof(self) weakSelf = self;
        [MKM loadMainDataCompletionHandler:^(int result) {
            (void)result;
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf) return;
                NSArray<MainKindsModel *> *reloaded = [MKM visibleMainKindsSnapshot];
                if (reloaded.count == 0) reloaded = [MKM.MainKindsArray copy];
                if (reloaded.count > 0) {
                    [strongSelf pp_presentMainCategoryPickerForConfig:config];
                }
            });
        }];
        return;
    }

    __weak typeof(self) weakSelf = self;
    PPSelectOptionViewController *vc = [[PPSelectOptionViewController alloc]
        initWithOptions:options
                  title:config.title
                    row:nil
       presentationStyle:PPSelectOptionPresentationSheet
             completion:^(id _Nullable selectedObject) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            [strongSelf pp_restoreSelectorSheetPresentationFocusAnimated:YES];
            if (![selectedObject isKindOfClass:[MainKindsModel class]]) {
                strongSelf.selectedKind = nil;
                strongSelf.adModel.category = 0;
                strongSelf.adModel.subcategory = 0;
                [strongSelf.basicFormView setValue:@"" forIdentifier:kcategory];
                [strongSelf.basicFormView setValue:@"" forIdentifier:ksubcategory];
                [strongSelf.basicFormView setFieldEnabled:NO identifier:ksubcategory];
            } else {
                MainKindsModel *kind = (MainKindsModel *)selectedObject;
                BOOL changedKind = (strongSelf.adModel.category != kind.ID);
                strongSelf.selectedKind = kind;
                strongSelf.adModel.category = kind.ID;
                [strongSelf.basicFormView setValue:[strongSelf pp_localizedKindDisplayName:kind] forIdentifier:kcategory];
                [strongSelf.basicFormView setErrorText:nil forIdentifier:kcategory];
                if (changedKind) {
                    strongSelf.adModel.subcategory = 0;
                    [strongSelf.basicFormView setValue:@"" forIdentifier:ksubcategory];
                }
                [strongSelf.basicFormView setErrorText:nil forIdentifier:ksubcategory];
                [strongSelf.basicFormView setFieldEnabled:(kind.SubKindsArray.count > 0) identifier:ksubcategory];
            }
            if (!strongSelf.isHydratingFormData) {
                strongSelf.hasUserModifiedForm = YES;
            }
            [strongSelf pp_refreshFormHeroContent];
            [strongSelf pp_updateStudioReadinessRadarAnimated:YES];
        });
    }];
    vc.selectedOption = self.selectedKind;
    vc.optionTitleProvider = ^NSString * _Nonnull(id option) {
        if ([option isKindOfClass:[MainKindsModel class]]) {
            return [weakSelf pp_localizedKindDisplayName:(MainKindsModel *)option] ?: @"";
        }
        return @"";
    };
    vc.onDismiss = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf pp_restoreSelectorSheetPresentationFocusAnimated:YES];
        });
    };
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    vc.presentationController.delegate = self;
    if (@available(iOS 15.0, *)) {
        vc.sheetPresentationController.delegate = self;
    }
    [self pp_prepareSelectorSheetPresentationForField:config.identifier];
    [PPFunc presentSheetFrom:self sheetVC:vc detentStyle:PPSheetDetentStyle80];
}

- (void)pp_presentSubCategoryPickerForConfig:(PPFormFieldConfig *)config {
    if (!self.selectedKind.SubKindsArray.count) return;
    __weak typeof(self) weakSelf = self;
    PPSelectOptionViewController *vc = [[PPSelectOptionViewController alloc]
        initWithOptions:self.selectedKind.SubKindsArray
                  title:config.title
                    row:nil
       presentationStyle:PPSelectOptionPresentationSheet
             completion:^(id _Nullable selectedObject) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            [strongSelf pp_restoreSelectorSheetPresentationFocusAnimated:YES];
            if (![selectedObject isKindOfClass:[SubKindModel class]]) return;
            SubKindModel *sub = (SubKindModel *)selectedObject;
            strongSelf.adModel.subcategory = sub.ID;
            [strongSelf.basicFormView setValue:[strongSelf pp_localizedSubKindDisplayName:sub] forIdentifier:ksubcategory];
            [strongSelf.basicFormView setErrorText:nil forIdentifier:ksubcategory];
            if (!strongSelf.isHydratingFormData) {
                strongSelf.hasUserModifiedForm = YES;
            }
            [strongSelf pp_updateStudioReadinessRadarAnimated:YES];
        });
    }];
    SubKindModel *currentSub = nil;
    if (self.adModel.subcategory > 0) {
        currentSub = [self.selectedKind subKindForID:self.adModel.subcategory];
    }
    vc.selectedOption = currentSub;
    vc.optionTitleProvider = ^NSString * _Nonnull(id option) {
        if ([option isKindOfClass:[SubKindModel class]]) {
            return [weakSelf pp_localizedSubKindDisplayName:(SubKindModel *)option] ?: @"";
        }
        return @"";
    };
    vc.onDismiss = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf pp_restoreSelectorSheetPresentationFocusAnimated:YES];
        });
    };
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    vc.presentationController.delegate = self;
    if (@available(iOS 15.0, *)) {
        vc.sheetPresentationController.delegate = self;
    }
    [self pp_prepareSelectorSheetPresentationForField:config.identifier];
    [PPFunc presentSheetFrom:self sheetVC:vc detentStyle:PPSheetDetentStyle80];
}

- (void)pp_presentGenderPickerForConfig:(PPFormFieldConfig *)config {
    __weak typeof(self) weakSelf = self;
    NSArray *options = [self pp_genderSelectorOptions];
    PPSelectOptionViewController *vc = [[PPSelectOptionViewController alloc]
        initWithOptions:options
                  title:config.title
                    row:nil
       presentationStyle:PPSelectOptionPresentationSheet
             completion:^(id _Nullable selectedObject) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf pp_restoreSelectorSheetPresentationFocusAnimated:YES];
            PPAdGenderOption *option = [weakSelf pp_genderOptionFromValue:selectedObject];
            [weakSelf pp_applyGenderSelectionToAdModel:option];
            [weakSelf pp_rebuildFormFields];
            if (!weakSelf.isHydratingFormData) {
                weakSelf.hasUserModifiedForm = YES;
            }
        });
    }];
    vc.selectedOption = [self pp_genderOptionForAdModel];
    vc.showSearchBar = NO;
    vc.isGenderSelector = YES;
    vc.onDismiss = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf pp_restoreSelectorSheetPresentationFocusAnimated:YES];
        });
    };

    // Keep UIKit's floating sheet chrome direction-neutral. The option
    // controller continues to apply Arabic/English semantics to its own
    // table, header, and cells, while the outer presentation remains centered
    // with equal physical margins in both layout directions.
    UINavigationController *sheetContainer = [[UINavigationController alloc] initWithRootViewController:vc];
    sheetContainer.navigationBarHidden = YES;
    sheetContainer.modalPresentationStyle = UIModalPresentationPageSheet;
    sheetContainer.view.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    sheetContainer.presentationController.delegate = self;
    if (@available(iOS 15.0, *)) {
        sheetContainer.sheetPresentationController.delegate = self;
    }
    [self pp_prepareSelectorSheetPresentationForField:config.identifier];
    [self presentViewController:sheetContainer animated:YES completion:nil];
}

#pragma mark - Build Form
- (void)initForm {
    self.view.backgroundColor = [self pp_adCanvasColor];
    self.view.clipsToBounds = YES;

    // The title and completeness meter are persistent screen chrome, not form content.
    UIView *header = [self pp_buildApexHeaderView];
    [self.view addSubview:header];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.backgroundColor = UIColor.clearColor;
    scroll.showsVerticalScrollIndicator = NO;
    scroll.showsHorizontalScrollIndicator = NO;
    scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    scroll.accessibilityIdentifier = @"addNewAd.formScroll";
    scroll.contentInset = UIEdgeInsetsMake(6, 0, 28, 0);
    scroll.scrollIndicatorInsets = UIEdgeInsetsMake(6, 0, 28, 0);
    [self.view addSubview:scroll];
    self.scrollView = scroll;

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.distribution = UIStackViewDistributionFill;
    stack.spacing = 14.0;
    stack.layoutMarginsRelativeArrangement = YES;
    stack.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(8.0, 18.0, 24.0, 18.0);
    [scroll addSubview:stack];
    self.contentStack = stack;

    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8.0],
        [header.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18.0],
        [header.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-18.0],
        [scroll.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:12.0],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor]
    ]];

    [self pp_setupFloatingActionDock];
    [self pp_rebuildFormFields];
}

- (PPFormStyle *)pp_adFormStyle {
    PPFormStyle *style = [PPFormStyle defaultStyle];
    style.groupedMode = YES;
    style.hideAccentStrip = YES;
    style.cardBackgroundColor = UIColor.clearColor;
    style.cardBorderColor = UIColor.clearColor;
    style.cardBorderWidth = 0.0;
    style.cardCornerRadius = 0.0;
    style.fieldLeading = 0.0;
    style.fieldTrailing = 0.0;
    style.fieldHorizontalInset = 14.0;
    style.fieldTopInset = 4.0;
    style.fieldBottomInset = 4.0;
    style.rowBottomInset = 8.0;
    style.minimumSingleLineFieldHeight = 48.0;
    style.minimumTextViewFieldHeight = 110.0;
    style.fieldBackgroundColor = PPAdFormMutedSurfaceColor();
    style.fieldBorderWidth = 1.0;
    style.fieldBorderColor = PPAdFormBorderColor();
    style.accentColor = PPAdFormAccentColor();
    style.primaryTextColor = PPAdFormPrimaryTextColor();
    style.secondaryTextColor = UIColor.ppTextSecondary ?: UIColor.secondaryLabelColor;
    style.titleFont = PPAdScaledFont([GM boldFontWithSize:13.0] ?: [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold], UIFontTextStyleFootnote);
    style.inputFont = PPAdScaledFont([GM MidFontWithSize:14.5] ?: [UIFont systemFontOfSize:14.5 weight:UIFontWeightMedium], UIFontTextStyleBody);
    style.placeholderFont = PPAdScaledFont([GM MidFontWithSize:14.0] ?: [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium], UIFontTextStyleBody);
    style.fieldCornerRadius = 13.0;
    style.stackSpacing = 10.0;
    style.shadowOpacity = 0.0;
    return style;
}

#pragma mark - Studio Helpers & Cards

- (UIView *)pp_createStudioCardContainer {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = UIColor.clearColor;
    card.layer.cornerRadius = 0.0;
    card.layer.borderWidth = 0.0;
    card.layer.shadowOpacity = 0.0;
    card.clipsToBounds = NO;
    return card;
}

- (UIView *)pp_createStudioCardHeaderWithIcon:(NSString *)symbolName
                                    iconColor:(UIColor *)iconColor
                                  iconBgColor:(UIColor *)iconBgColor
                                        title:(NSString *)title
                                     subtitle:(NSString *)subtitle
                                 trailingView:(nullable UIView *)trailingView
{
    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageView *iconView = [[UIImageView alloc] init];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold];
    iconView.image = [[UIImage systemImageNamed:symbolName withConfiguration:config] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    iconView.isAccessibilityElement = NO;
    iconView.tintColor = iconColor;
    iconView.contentMode = UIViewContentModeCenter;
    iconView.backgroundColor = iconBgColor;
    iconView.layer.cornerRadius = 10.0;
    iconView.layer.masksToBounds = YES;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.font = PPAdScaledFont([GM boldFontWithSize:16.0] ?: [UIFont systemFontOfSize:16.0 weight:UIFontWeightBold], UIFontTextStyleHeadline);
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.numberOfLines = 2;
    titleLabel.textColor = PPAdFormPrimaryTextColor();
    titleLabel.text = title;

    UILabel *subLabel = [[UILabel alloc] init];
    subLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subLabel.font = PPAdScaledFont([GM fontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular], UIFontTextStyleSubheadline);
    subLabel.adjustsFontForContentSizeCategory = YES;
    subLabel.numberOfLines = 2;
    subLabel.textColor = UIColor.ppTextSecondary ?: UIColor.secondaryLabelColor;
    subLabel.numberOfLines = 2;
    subLabel.text = subtitle;

    UIStackView *textStack = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, subLabel]];
    textStack.translatesAutoresizingMaskIntoConstraints = NO;
    textStack.axis = UILayoutConstraintAxisVertical;
    textStack.spacing = 2.0;

    UIStackView *leadingStack = [[UIStackView alloc] initWithArrangedSubviews:@[iconView, textStack]];
    leadingStack.translatesAutoresizingMaskIntoConstraints = NO;
    leadingStack.axis = UILayoutConstraintAxisHorizontal;
    leadingStack.spacing = 10.0;
    leadingStack.alignment = UIStackViewAlignmentCenter;

    [header addSubview:leadingStack];

    [NSLayoutConstraint activateConstraints:@[
        [iconView.widthAnchor constraintEqualToConstant:36.0],
        [iconView.heightAnchor constraintEqualToConstant:36.0],
        [leadingStack.topAnchor constraintEqualToAnchor:header.topAnchor],
        [leadingStack.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [leadingStack.bottomAnchor constraintEqualToAnchor:header.bottomAnchor]
    ]];

    if (trailingView) {
        trailingView.translatesAutoresizingMaskIntoConstraints = NO;
        [header addSubview:trailingView];
        [NSLayoutConstraint activateConstraints:@[
            [trailingView.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
            [trailingView.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
            [leadingStack.trailingAnchor constraintLessThanOrEqualToAnchor:trailingView.leadingAnchor constant:-8.0]
        ]];
    } else {
        [leadingStack.trailingAnchor constraintLessThanOrEqualToAnchor:header.trailingAnchor];
    }

    return header;
}

- (UIView *)pp_buildApexHeaderView {
    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    header.backgroundColor = UIColor.clearColor;
    header.accessibilityIdentifier = @"addNewAd.header";
    self.studioApexHeaderView = header;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.font = PPAdScaledFont([GM boldFontWithSize:24.0] ?: [UIFont systemFontOfSize:24.0 weight:UIFontWeightBold], UIFontTextStyleTitle2);
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.textColor = PPAdFormPrimaryTextColor();
    titleLabel.numberOfLines = 2;
    titleLabel.text = (self.mode == AdEditorModeEdit)
        ? [self pp_localizedStringForKey:@"EditAdTitle" fallback:@"Edit Ad"]
        : [self pp_localizedStringForKey:@"addNewAd" fallback:@"Add New Ad"];
    titleLabel.textAlignment = PPAdCurrentTextAlignment();
    self.studioHeaderTitleLabel = titleLabel;

    UIButton *closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    closeButton.translatesAutoresizingMaskIntoConstraints = NO;
    closeButton.backgroundColor = PPAdFormSurfaceColor();
    closeButton.layer.cornerRadius = 14.0;
    closeButton.layer.cornerCurve = kCACornerCurveContinuous;
    closeButton.layer.borderWidth = 1.0;
    closeButton.layer.borderColor = PPAdFormBorderColor().CGColor;
    UIImageSymbolConfiguration *closeConfig = [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:UIImageSymbolWeightSemibold];
    [closeButton setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:closeConfig] forState:UIControlStateNormal];
    closeButton.tintColor = UIColor.ppTextSecondary ?: UIColor.secondaryLabelColor;
    closeButton.accessibilityLabel = [self pp_localizedStringForKey:@"Cancel" fallback:@"Cancel"];
    closeButton.accessibilityHint = [self pp_localizedStringForKey:@"ad_close_accessibility_hint" fallback:@"Close the pet ad editor"];
    closeButton.accessibilityIdentifier = @"addNewAd.closeButton";
    [closeButton addTarget:self action:@selector(pp_handleBackNavigation) forControlEvents:UIControlEventTouchUpInside];
    self.studioHeaderCloseButton = closeButton;

    UIStackView *titleRow = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, closeButton]];
    titleRow.translatesAutoresizingMaskIntoConstraints = NO;
    titleRow.axis = UILayoutConstraintAxisHorizontal;
    titleRow.alignment = UIStackViewAlignmentCenter;
    titleRow.spacing = 12.0;
    titleRow.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.studioHeaderTitleRow = titleRow;
    [titleLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [closeButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.font = PPAdScaledFont([GM MidFontWithSize:13.0] ?: [UIFont systemFontOfSize:13.0], UIFontTextStyleSubheadline);
    subtitleLabel.adjustsFontForContentSizeCategory = YES;
    subtitleLabel.textColor = UIColor.ppTextSecondary ?: UIColor.secondaryLabelColor;
    subtitleLabel.numberOfLines = 2;
    subtitleLabel.textAlignment = PPAdCurrentTextAlignment();
    subtitleLabel.text = [self pp_localizedStringForKey:@"ad_create_subtitle" fallback:@"Help the right person discover your pet."];
    self.studioHeaderSubtitleLabel = subtitleLabel;

    UILabel *progressTitle = [[UILabel alloc] init];
    progressTitle.translatesAutoresizingMaskIntoConstraints = NO;
    progressTitle.font = PPAdScaledFont([GM MidFontWithSize:11.5] ?: [UIFont systemFontOfSize:11.5], UIFontTextStyleCaption1);
    progressTitle.adjustsFontForContentSizeCategory = YES;
    progressTitle.textColor = UIColor.ppTextSecondary ?: UIColor.secondaryLabelColor;
    progressTitle.text = [self pp_localizedStringForKey:@"ad_progress_title" fallback:@"Listing completeness"];
    progressTitle.textAlignment = PPAdCurrentTextAlignment();
    self.studioHeaderProgressTitleLabel = progressTitle;

    self.studioReadinessPercentLabel = [[UILabel alloc] init];
    self.studioReadinessPercentLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.studioReadinessPercentLabel.font = PPAdScaledFont([GM boldFontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0 weight:UIFontWeightBold], UIFontTextStyleCaption1);
    self.studioReadinessPercentLabel.adjustsFontForContentSizeCategory = YES;
    self.studioReadinessPercentLabel.textColor = PPAdFormAccentColor();
    self.studioReadinessPercentLabel.textAlignment = PPAdCurrentTextAlignment();
    self.studioReadinessPercentLabel.text = @"0%";

    UIStackView *progressMeta = [[UIStackView alloc] initWithArrangedSubviews:@[progressTitle, self.studioReadinessPercentLabel]];
    progressMeta.translatesAutoresizingMaskIntoConstraints = NO;
    progressMeta.axis = UILayoutConstraintAxisHorizontal;
    progressMeta.alignment = UIStackViewAlignmentCenter;
    progressMeta.distribution = UIStackViewDistributionFill;
    progressMeta.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.studioHeaderProgressMetaStack = progressMeta;

    self.studioReadinessProgressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.studioReadinessProgressView.translatesAutoresizingMaskIntoConstraints = NO;
    self.studioReadinessProgressView.progress = 0.0;
    self.studioReadinessProgressView.progressTintColor = PPAdFormAccentColor();
    self.studioReadinessProgressView.trackTintColor = PPAdFormBorderColor();
    self.studioReadinessProgressView.layer.cornerRadius = 2.0;
    self.studioReadinessProgressView.clipsToBounds = YES;
    self.studioReadinessProgressView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.studioReadinessProgressView.accessibilityLabel = [self pp_localizedStringForKey:@"ad_progress_title" fallback:@"Listing completeness"];
    self.studioReadinessProgressView.accessibilityIdentifier = @"addNewAd.completenessProgress";

    self.studioRadarAdviceLabel = [[UILabel alloc] init];
    self.studioRadarAdviceLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.studioRadarAdviceLabel.font = PPAdScaledFont([GM MidFontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0], UIFontTextStyleFootnote);
    self.studioRadarAdviceLabel.adjustsFontForContentSizeCategory = YES;
    self.studioRadarAdviceLabel.textColor = UIColor.ppTextSecondary ?: UIColor.secondaryLabelColor;
    self.studioRadarAdviceLabel.numberOfLines = 2;
    self.studioRadarAdviceLabel.textAlignment = PPAdCurrentTextAlignment();
    self.studioRadarAdviceLabel.accessibilityIdentifier = @"addNewAd.nextRequirement";

    UIStackView *headerStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        titleRow, subtitleLabel, progressMeta, self.studioReadinessProgressView, self.studioRadarAdviceLabel
    ]];
    headerStack.translatesAutoresizingMaskIntoConstraints = NO;
    headerStack.axis = UILayoutConstraintAxisVertical;
    headerStack.alignment = UIStackViewAlignmentFill;
    headerStack.spacing = 7.0;
    headerStack.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.studioHeaderStackView = headerStack;
    [header addSubview:headerStack];

    [NSLayoutConstraint activateConstraints:@[
        [closeButton.widthAnchor constraintEqualToConstant:44.0],
        [closeButton.heightAnchor constraintEqualToConstant:44.0],
        [self.studioReadinessProgressView.heightAnchor constraintEqualToConstant:4.0],
        [headerStack.topAnchor constraintEqualToAnchor:header.topAnchor],
        [headerStack.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [headerStack.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [headerStack.bottomAnchor constraintEqualToAnchor:header.bottomAnchor]
    ]];
    return header;
}

- (void)pp_refreshStudioHeaderLocalization
{
    if (!self.studioApexHeaderView) return;

    UISemanticContentAttribute semantic = PPAdCurrentSemanticAttribute();
    self.studioApexHeaderView.semanticContentAttribute = semantic;
    self.studioHeaderStackView.semanticContentAttribute = semantic;
    self.studioHeaderTitleRow.semanticContentAttribute = semantic;
    self.studioHeaderProgressMetaStack.semanticContentAttribute = semantic;
    self.studioHeaderCloseButton.semanticContentAttribute = semantic;
    self.studioReadinessProgressView.semanticContentAttribute = semantic;

    self.studioHeaderTitleLabel.text = (self.mode == AdEditorModeEdit)
        ? [self pp_localizedStringForKey:@"EditAdTitle" fallback:@"Edit Ad"]
        : [self pp_localizedStringForKey:@"addNewAd" fallback:@"Add New Ad"];
    self.studioHeaderSubtitleLabel.text =
        [self pp_localizedStringForKey:@"ad_create_subtitle" fallback:@"Help the right person discover your pet."];
    self.studioHeaderProgressTitleLabel.text =
        [self pp_localizedStringForKey:@"ad_progress_title" fallback:@"Listing completeness"];
    self.studioHeaderCloseButton.accessibilityLabel =
        [self pp_localizedStringForKey:@"Cancel" fallback:@"Cancel"];
    self.studioHeaderCloseButton.accessibilityHint =
        [self pp_localizedStringForKey:@"ad_close_accessibility_hint" fallback:@"Close the pet ad editor"];
    self.studioReadinessProgressView.accessibilityLabel =
        [self pp_localizedStringForKey:@"ad_progress_title" fallback:@"Listing completeness"];

    self.studioHeaderTitleLabel.textAlignment = PPAdCurrentTextAlignment();
    self.studioHeaderSubtitleLabel.textAlignment = PPAdCurrentTextAlignment();
    self.studioHeaderProgressTitleLabel.textAlignment = PPAdCurrentTextAlignment();
    self.studioReadinessPercentLabel.textAlignment = PPAdCurrentTextAlignment();
    self.studioRadarAdviceLabel.textAlignment = PPAdCurrentTextAlignment();
    [self.studioApexHeaderView setNeedsLayout];
}

- (UIView *)pp_buildMediaStudioCardView {
    UIView *card = [self pp_createStudioCardContainer];
    self.studioMediaCardView = card;
    card.accessibilityIdentifier = @"addNewAd.mediaSection";

    // Trailing badge
    UILabel *countBadge = [[UILabel alloc] init];
    countBadge.translatesAutoresizingMaskIntoConstraints = NO;
    countBadge.font = [GM boldFontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0 weight:UIFontWeightBold];
    countBadge.textColor = UIColor.secondaryLabelColor;
    countBadge.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithWhite:1.0 alpha:0.08]
            : [UIColor colorWithRed:0.95 green:0.94 blue:0.92 alpha:1.0];
    }];
    countBadge.layer.cornerRadius = 12.0;
    countBadge.layer.masksToBounds = YES;
    countBadge.textAlignment = NSTextAlignmentCenter;
    NSInteger mediaLimit = self.imageCollection.maxImageCount > 0 ? self.imageCollection.maxImageCount : 8;
    countBadge.text = [NSString stringWithFormat:[self pp_localizedStringForKey:@"ad_media_count" fallback:@"%@ / %@"],
                       [self pp_localizedMediaIndexText:[self safeMediaOutputCount]],
                       [self pp_localizedMediaIndexText:mediaLimit]];
    self.studioMediaCountBadgeLabel = countBadge;

    UIView *header = [self pp_createStudioCardHeaderWithIcon:@"photo.stack.fill"
                                                   iconColor:PPAdFormAccentColor()
        iconBgColor:[PPAdFormAccentColor() colorWithAlphaComponent:0.10]
                                                       title:[self pp_localizedStringForKey:@"ad_media_title" fallback:@"Pet photos"]
                                                    subtitle:[self pp_localizedStringForKey:@"ad_media_guidance" fallback:@"Add clear photos from different angles. Your first photo becomes the cover."]
                                                trailingView:countBadge];

    [NSLayoutConstraint activateConstraints:@[
        [countBadge.heightAnchor constraintEqualToConstant:24.0],
        [countBadge.widthAnchor constraintGreaterThanOrEqualToConstant:90.0]
    ]];

    // Horizontal media scroll view
    UIScrollView *mediaScroll = [[UIScrollView alloc] init];
    mediaScroll.translatesAutoresizingMaskIntoConstraints = NO;
    mediaScroll.showsHorizontalScrollIndicator = NO;
    mediaScroll.alwaysBounceHorizontal = YES;
    mediaScroll.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.studioMediaScrollView = mediaScroll;

    UIStackView *mediaStack = [[UIStackView alloc] init];
    mediaStack.translatesAutoresizingMaskIntoConstraints = NO;
    mediaStack.axis = UILayoutConstraintAxisHorizontal;
    mediaStack.spacing = 12.0;
    mediaStack.alignment = UIStackViewAlignmentCenter;
    self.studioMediaThumbnailsStack = mediaStack;
    self.studioMediaThumbnailsStack.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    [mediaScroll addSubview:mediaStack];

    [NSLayoutConstraint activateConstraints:@[
        [mediaScroll.heightAnchor constraintEqualToConstant:144.0],
        [mediaStack.topAnchor constraintEqualToAnchor:mediaScroll.contentLayoutGuide.topAnchor constant:4.0],
        [mediaStack.bottomAnchor constraintEqualToAnchor:mediaScroll.contentLayoutGuide.bottomAnchor constant:-4.0],
        [mediaStack.leadingAnchor constraintEqualToAnchor:mediaScroll.contentLayoutGuide.leadingAnchor],
        [mediaStack.trailingAnchor constraintEqualToAnchor:mediaScroll.contentLayoutGuide.trailingAnchor],
        [mediaStack.heightAnchor constraintEqualToAnchor:mediaScroll.frameLayoutGuide.heightAnchor constant:-8.0]
    ]];

    // Footnote
    UIImageView *shieldIcon = [[UIImageView alloc] init];
    shieldIcon.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *shieldConfig = [UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold];
    shieldIcon.image = [UIImage systemImageNamed:@"lock.shield.fill" withConfiguration:shieldConfig];
    shieldIcon.tintColor = [UIColor colorWithRed:0.06 green:0.73 blue:0.51 alpha:1.0];

    UILabel *footnoteLabel = [[UILabel alloc] init];
    footnoteLabel.translatesAutoresizingMaskIntoConstraints = NO;
    footnoteLabel.font = PPAdScaledFont([GM fontWithSize:11.5] ?: [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular], UIFontTextStyleFootnote);
    footnoteLabel.adjustsFontForContentSizeCategory = YES;
    footnoteLabel.textColor = UIColor.ppTextSecondary ?: UIColor.secondaryLabelColor;
    footnoteLabel.text = [self pp_localizedStringForKey:@"community_media_safe_inspection" fallback:@"Media undergoes security verification for community safety"];
    footnoteLabel.numberOfLines = 2;

    UIStackView *footnoteStack = [[UIStackView alloc] initWithArrangedSubviews:@[shieldIcon, footnoteLabel]];
    footnoteStack.translatesAutoresizingMaskIntoConstraints = NO;
    footnoteStack.axis = UILayoutConstraintAxisHorizontal;
    footnoteStack.spacing = 6.0;
    footnoteStack.alignment = UIStackViewAlignmentCenter;

    UIStackView *cardStack = [[UIStackView alloc] initWithArrangedSubviews:@[header, mediaScroll, footnoteStack]];
    cardStack.translatesAutoresizingMaskIntoConstraints = NO;
    cardStack.axis = UILayoutConstraintAxisVertical;
    cardStack.spacing = 14.0;
    [card addSubview:cardStack];

    [NSLayoutConstraint activateConstraints:@[
        [cardStack.topAnchor constraintEqualToAnchor:card.topAnchor constant:16.0],
        [cardStack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [cardStack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],
        [cardStack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16.0]
    ]];

    [self pp_refreshStudioMediaThumbnails];
    return card;
}

- (NSString *)pp_localizedMediaIndexText:(NSInteger)index {
    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    formatter.numberStyle = NSNumberFormatterDecimalStyle;
    formatter.locale = [NSLocale localeWithLocaleIdentifier:(Language.isRTL ? @"ar" : @"en")];
    return [formatter stringFromNumber:@(index)] ?: [NSString stringWithFormat:@"%ld", (long)index];
}

- (void)pp_refreshStudioMediaThumbnails {
    if (!self.studioMediaThumbnailsStack) return;

    for (UIView *view in self.studioMediaThumbnailsStack.arrangedSubviews) {
        [self.studioMediaThumbnailsStack removeArrangedSubview:view];
        [view removeFromSuperview];
    }

    NSArray<UIImage *> *images = [self safeMediaOutputArray];
    NSInteger count = images.count;
    NSInteger mediaLimit = self.imageCollection.maxImageCount > 0 ? self.imageCollection.maxImageCount : 8;

    if (self.studioMediaCountBadgeLabel) {
        self.studioMediaCountBadgeLabel.text = [NSString stringWithFormat:[self pp_localizedStringForKey:@"ad_media_count" fallback:@"%@ / %@"],
                                                 [self pp_localizedMediaIndexText:count],
                                                 [self pp_localizedMediaIndexText:mediaLimit]];
        if (count > 0) {
            self.studioMediaCountBadgeLabel.textColor = UIColor.systemGreenColor;
            self.studioMediaCountBadgeLabel.backgroundColor = [UIColor.systemGreenColor colorWithAlphaComponent:0.12];
        } else {
            self.studioMediaCountBadgeLabel.textColor = UIColor.ppTextSecondary ?: UIColor.secondaryLabelColor;
            self.studioMediaCountBadgeLabel.backgroundColor = PPAdFormMutedSurfaceColor();
        }
    }

    // Keep the first persisted media item first: it is the listing cover.
    // The add tile follows selected media so the cover is always the visual anchor.
    PPDashedAddMediaButton *pendingAddButton = nil;
    if (count < mediaLimit) {
        CGFloat addWidth = (count == 0) ? 124.0 : 104.0;
        CGFloat addHeight = (count == 0) ? 136.0 : 116.0;
        PPDashedAddMediaButton *addButton = [[PPDashedAddMediaButton alloc] initWithFrame:CGRectMake(0, 0, addWidth, addHeight)];
        addButton.translatesAutoresizingMaskIntoConstraints = NO;
        addButton.layer.cornerRadius = 16.0;
        addButton.layer.cornerCurve = kCACornerCurveContinuous;
        addButton.backgroundColor = PPAdFormMutedSurfaceColor();
        addButton.accessibilityLabel = [self pp_localizedStringForKey:@"ad_media_add_accessibility_label" fallback:@"Add pet photos or video"];
        addButton.accessibilityHint = [self pp_localizedStringForKey:@"ad_media_add_accessibility_hint" fallback:@"Choose up to 8 clear photos or videos."];
        addButton.accessibilityIdentifier = @"addNewAd.addMediaButton";

        UIView *cameraCircle = [[UIView alloc] init];
        cameraCircle.translatesAutoresizingMaskIntoConstraints = NO;
        cameraCircle.userInteractionEnabled = NO;
        cameraCircle.backgroundColor = [PPAdFormAccentColor() colorWithAlphaComponent:0.10];
        cameraCircle.layer.cornerRadius = 24.0;

        UIImageView *cameraIcon = [[UIImageView alloc] init];
        cameraIcon.translatesAutoresizingMaskIntoConstraints = NO;
        UIImageSymbolConfiguration *cameraConfig = [UIImageSymbolConfiguration configurationWithPointSize:19.0 weight:UIImageSymbolWeightSemibold];
        cameraIcon.image = [UIImage systemImageNamed:@"camera.fill" withConfiguration:cameraConfig];
        cameraIcon.tintColor = PPAdFormAccentColor();
        [cameraCircle addSubview:cameraIcon];

        UILabel *addLabel = [[UILabel alloc] init];
        addLabel.translatesAutoresizingMaskIntoConstraints = NO;
        addLabel.userInteractionEnabled = NO;
        addLabel.font = PPAdScaledFont([GM boldFontWithSize:11.0] ?: [UIFont systemFontOfSize:11.0 weight:UIFontWeightBold], UIFontTextStyleCaption1);
        addLabel.adjustsFontForContentSizeCategory = YES;
        addLabel.textColor = PPAdFormAccentColor();
        addLabel.textAlignment = NSTextAlignmentCenter;
        addLabel.numberOfLines = 2;
        addLabel.text = [self pp_localizedStringForKey:@"community_add_media" fallback:@"Add photos or video"];

        UIStackView *buttonContent = [[UIStackView alloc] initWithArrangedSubviews:@[cameraCircle, addLabel]];
        buttonContent.translatesAutoresizingMaskIntoConstraints = NO;
        buttonContent.userInteractionEnabled = NO;
        buttonContent.axis = UILayoutConstraintAxisVertical;
        buttonContent.spacing = 8.0;
        buttonContent.alignment = UIStackViewAlignmentCenter;
        [addButton addSubview:buttonContent];

        [NSLayoutConstraint activateConstraints:@[
            [addButton.widthAnchor constraintEqualToConstant:addWidth],
            [addButton.heightAnchor constraintEqualToConstant:addHeight],
            [cameraCircle.widthAnchor constraintEqualToConstant:48.0],
            [cameraCircle.heightAnchor constraintEqualToConstant:48.0],
            [cameraIcon.centerXAnchor constraintEqualToAnchor:cameraCircle.centerXAnchor],
            [cameraIcon.centerYAnchor constraintEqualToAnchor:cameraCircle.centerYAnchor],
            [buttonContent.centerXAnchor constraintEqualToAnchor:addButton.centerXAnchor],
            [buttonContent.centerYAnchor constraintEqualToAnchor:addButton.centerYAnchor],
            [buttonContent.leadingAnchor constraintGreaterThanOrEqualToAnchor:addButton.leadingAnchor constant:6.0],
            [buttonContent.trailingAnchor constraintLessThanOrEqualToAnchor:addButton.trailingAnchor constant:-6.0]
        ]];

        [addButton addTarget:self action:@selector(pp_handleAddMediaTapped) forControlEvents:UIControlEventTouchUpInside];
        pendingAddButton = addButton;
    }

    for (NSInteger index = 0; index < count; index++) {
        UIImage *image = images[index];
        UIView *thumbnail = [[UIView alloc] init];
        thumbnail.translatesAutoresizingMaskIntoConstraints = NO;
        thumbnail.layer.cornerRadius = 16.0;
        thumbnail.layer.cornerCurve = kCACornerCurveContinuous;
        thumbnail.layer.masksToBounds = YES;
        thumbnail.layer.borderWidth = 1.0;
        thumbnail.layer.borderColor = PPAdFormBorderColor().CGColor;
        thumbnail.isAccessibilityElement = NO;

        UIImageView *imageView = [[UIImageView alloc] initWithImage:image];
        imageView.translatesAutoresizingMaskIntoConstraints = NO;
        imageView.contentMode = UIViewContentModeScaleAspectFill;
        imageView.clipsToBounds = YES;
        imageView.userInteractionEnabled = YES;
        imageView.isAccessibilityElement = YES;
        imageView.accessibilityTraits = UIAccessibilityTraitButton;
        imageView.tag = index;

        NSString *localizedIndex = [self pp_localizedMediaIndexText:index + 1];
        NSString *accessibilityKey = (index == 0) ? @"ad_media_cover_accessibility_label" : @"ad_media_photo_accessibility_label";
        NSString *accessibilityFallback = (index == 0) ? @"Cover photo %@" : @"Photo %@";
        imageView.accessibilityLabel = [NSString stringWithFormat:[self pp_localizedStringForKey:accessibilityKey fallback:accessibilityFallback], localizedIndex];
        imageView.accessibilityHint = [self pp_localizedStringForKey:@"ad_media_preview_accessibility_hint" fallback:@"Double-tap to preview this photo."];
        [thumbnail addSubview:imageView];

        CGFloat thumbnailWidth = (index == 0) ? 124.0 : 104.0;
        CGFloat thumbnailHeight = (index == 0) ? 136.0 : 116.0;
        [NSLayoutConstraint activateConstraints:@[
            [thumbnail.widthAnchor constraintEqualToConstant:thumbnailWidth],
            [thumbnail.heightAnchor constraintEqualToConstant:thumbnailHeight],
            [imageView.topAnchor constraintEqualToAnchor:thumbnail.topAnchor],
            [imageView.leadingAnchor constraintEqualToAnchor:thumbnail.leadingAnchor],
            [imageView.trailingAnchor constraintEqualToAnchor:thumbnail.trailingAnchor],
            [imageView.bottomAnchor constraintEqualToAnchor:thumbnail.bottomAnchor]
        ]];

        if (index == 0) {
            UIView *coverPill = [[UIView alloc] init];
            coverPill.translatesAutoresizingMaskIntoConstraints = NO;
            coverPill.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.68];
            coverPill.layer.cornerRadius = 8.0;
            coverPill.isAccessibilityElement = NO;

            UILabel *coverLabel = [[UILabel alloc] init];
            coverLabel.translatesAutoresizingMaskIntoConstraints = NO;
            coverLabel.font = PPAdScaledFont([GM boldFontWithSize:10.0] ?: [UIFont systemFontOfSize:10.0 weight:UIFontWeightBold], UIFontTextStyleCaption2);
            coverLabel.adjustsFontForContentSizeCategory = YES;
            coverLabel.textColor = UIColor.whiteColor;
            coverLabel.text = [self pp_localizedStringForKey:@"community_media_cover_badge" fallback:@"Cover photo"];
            [coverPill addSubview:coverLabel];
            [thumbnail addSubview:coverPill];

            [NSLayoutConstraint activateConstraints:@[
                [coverPill.leadingAnchor constraintEqualToAnchor:thumbnail.leadingAnchor constant:6.0],
                [coverPill.bottomAnchor constraintEqualToAnchor:thumbnail.bottomAnchor constant:-6.0],
                [coverPill.heightAnchor constraintEqualToConstant:20.0],
                [coverLabel.leadingAnchor constraintEqualToAnchor:coverPill.leadingAnchor constant:7.0],
                [coverLabel.trailingAnchor constraintEqualToAnchor:coverPill.trailingAnchor constant:-7.0],
                [coverLabel.centerYAnchor constraintEqualToAnchor:coverPill.centerYAnchor]
            ]];
        }

        UIButton *deleteButton = [UIButton buttonWithType:UIButtonTypeCustom];
        deleteButton.translatesAutoresizingMaskIntoConstraints = NO;
        deleteButton.tag = index;
        deleteButton.layer.cornerRadius = 22.0;
        deleteButton.layer.cornerCurve = kCACornerCurveContinuous;
        deleteButton.backgroundColor = [UIColor.systemRedColor colorWithAlphaComponent:0.96];
        deleteButton.clipsToBounds = YES;
        UIImageSymbolConfiguration *deleteConfig = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
        [deleteButton setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:deleteConfig] forState:UIControlStateNormal];
        deleteButton.tintColor = UIColor.whiteColor;
        deleteButton.accessibilityLabel = [NSString stringWithFormat:[self pp_localizedStringForKey:@"ad_media_delete_photo" fallback:@"Delete photo %@"], localizedIndex];
        deleteButton.accessibilityHint = [self pp_localizedStringForKey:@"ad_media_delete_accessibility_hint" fallback:@"Remove this photo from the ad."];
        deleteButton.accessibilityIdentifier = [NSString stringWithFormat:@"addNewAd.deleteMedia.%ld", (long)index];
        [deleteButton addTarget:self action:@selector(pp_handleDeleteThumbnailTapped:) forControlEvents:UIControlEventTouchUpInside];
        [thumbnail addSubview:deleteButton];

        [NSLayoutConstraint activateConstraints:@[
            [deleteButton.trailingAnchor constraintEqualToAnchor:thumbnail.trailingAnchor constant:-4.0],
            [deleteButton.topAnchor constraintEqualToAnchor:thumbnail.topAnchor constant:4.0],
            [deleteButton.widthAnchor constraintEqualToConstant:44.0],
            [deleteButton.heightAnchor constraintEqualToConstant:44.0]
        ]];

        UITapGestureRecognizer *previewTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pp_handleThumbnailPreviewTapped:)];
        [imageView addGestureRecognizer:previewTap];
        [self.studioMediaThumbnailsStack addArrangedSubview:thumbnail];
    }

    // The selected cover is always first; the add affordance is the final rail item.
    if (pendingAddButton) {
        [self.studioMediaThumbnailsStack addArrangedSubview:pendingAddButton];
    }
}

- (void)pp_handleAddMediaTapped {
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic impactOccurred];
    [self.imageCollection presentPickerFromViewController:self];
}

- (void)pp_handleDeleteThumbnailTapped:(UIButton *)sender {
    NSInteger index = sender.tag;
    if (index >= 0 && index < [self.imageCollection imageCount]) {
        UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        [haptic impactOccurred];
        [self.imageCollection removeImageAtIndex:index];
    }
}

- (void)pp_handleThumbnailPreviewTapped:(UITapGestureRecognizer *)tap {
    NSInteger index = tap.view.tag;
    if (index >= 0 && index < [self safeMediaOutputCount]) {
        [self openImagePreviewAtIndex:index];
    }
}

- (UIView *)pp_buildCategoryCardView {
    UIView *card = [self pp_createStudioCardContainer];
    self.studioCategoryCardView = card;
    card.accessibilityIdentifier = @"addNewAd.identitySection";

    UIView *header = [self pp_createStudioCardHeaderWithIcon:@"pawprint.fill"
                                                   iconColor:PPAdFormAccentColor()
        iconBgColor:[PPAdFormAccentColor() colorWithAlphaComponent:0.10]
                                                       title:[self pp_localizedStringForKey:@"ad_pet_identity_title" fallback:@"Pet identity"]
                                                    subtitle:[self pp_localizedStringForKey:@"ad_pet_identity_subtitle" fallback:@"Choose the species and breed."]
                                                trailingView:nil];

    UIStackView *cardStack = [[UIStackView alloc] initWithArrangedSubviews:@[header, self.basicFormView]];
    cardStack.translatesAutoresizingMaskIntoConstraints = NO;
    cardStack.axis = UILayoutConstraintAxisVertical;
    cardStack.spacing = 12.0;
    cardStack.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    [card addSubview:cardStack];

    [NSLayoutConstraint activateConstraints:@[
        [cardStack.topAnchor constraintEqualToAnchor:card.topAnchor constant:16.0],
        [cardStack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [cardStack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],
        [cardStack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16.0]
    ]];

    return card;
}

- (NSString *)pp_symbolForMainKind:(MainKindsModel *)kind {
    NSString *icon = kind.KindIconName ?: @"";
    if (icon.length > 0 && [UIImage systemImageNamed:icon]) {
        return icon;
    }
    NSString *nameLower = (kind.KindNameEn ?: kind.KindName ?: @"").lowercaseString;
    NSString *nameAr = kind.KindNameAr ?: @"";
    if ([nameLower containsString:@"cat"] || [nameAr containsString:@"قط"]) {
        return @"cat.fill";
    }
    if ([nameLower containsString:@"dog"] || [nameAr containsString:@"كلب"]) {
        return @"dog.fill";
    }
    if ([nameLower containsString:@"bird"] || [nameLower containsString:@"falcon"] || [nameAr containsString:@"طير"] || [nameAr containsString:@"صقر"]) {
        return @"bird.fill";
    }
    if ([nameLower containsString:@"rabbit"] || [nameLower containsString:@"hare"] || [nameAr containsString:@"أرنب"] || [nameAr containsString:@"ارانب"]) {
        return @"hare.fill";
    }
    if ([nameLower containsString:@"fish"] || [nameAr containsString:@"سمك"] || [nameAr containsString:@"أسماك"]) {
        return @"fish.fill";
    }
    if ([nameLower containsString:@"turtle"] || [nameAr containsString:@"سلحف"] || [nameAr containsString:@"سلاحف"]) {
        return @"tortoise.fill";
    }
    if ([nameLower containsString:@"horse"] || [nameAr containsString:@"خيل"] || [nameAr containsString:@"خيول"]) {
        return @"figure.equestrian.sports";
    }
    return @"pawprint.fill";
}

- (UIView *)pp_buildAppearanceCardView {
    UIView *card = [self pp_createStudioCardContainer];
    self.studioAppearanceCardView = card;
    card.accessibilityIdentifier = @"addNewAd.detailsSection";

    UIView *header = [self pp_createStudioCardHeaderWithIcon:@"sparkles"
                                                   iconColor:PPAdFormAccentColor()
        iconBgColor:[PPAdFormAccentColor() colorWithAlphaComponent:0.10]
                                                       title:[self pp_localizedStringForKey:@"ad_pet_details_title" fallback:@"Pet details"]
                                                    subtitle:[self pp_localizedStringForKey:@"ad_pet_details_subtitle" fallback:@"Add the age; gender can remain unspecified if unknown."]
                                                trailingView:nil];

    UILabel *genderTitleLabel = [[UILabel alloc] init];
    genderTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    genderTitleLabel.font = PPAdScaledFont([GM boldFontWithSize:13.0] ?: [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold], UIFontTextStyleSubheadline);
    genderTitleLabel.adjustsFontForContentSizeCategory = YES;
    genderTitleLabel.textColor = PPAdFormPrimaryTextColor();
    genderTitleLabel.textAlignment = PPAdCurrentTextAlignment();
    genderTitleLabel.text = [self pp_localizedStringForKey:@"Gender" fallback:@"Gender"];

    UIStackView *genderPillsStack = [[UIStackView alloc] init];
    genderPillsStack.translatesAutoresizingMaskIntoConstraints = NO;
    genderPillsStack.axis = UILayoutConstraintAxisHorizontal;
    genderPillsStack.distribution = UIStackViewDistributionFillEqually;
    genderPillsStack.spacing = 8.0;
    genderPillsStack.semanticContentAttribute = PPAdCurrentSemanticAttribute();

    self.studioGenderMaleButton = [self pp_createGenderButtonWithTitle:[self pp_localizedStringForKey:@"Male" fallback:@"Male"]
                                                                symbol:@"figure.stand"
                                                                   tag:1];
    self.studioGenderFemaleButton = [self pp_createGenderButtonWithTitle:[self pp_localizedStringForKey:@"Female" fallback:@"Female"]
                                                                  symbol:@"figure.stand.dress"
                                                                     tag:2];
    self.studioGenderUndefinedButton = [self pp_createGenderButtonWithTitle:[self pp_localizedStringForKey:@"ad_gender_unspecified" fallback:@"Unspecified"]
                                                                     symbol:@"questionmark"
                                                                        tag:3];

    [genderPillsStack addArrangedSubview:self.studioGenderMaleButton];
    [genderPillsStack addArrangedSubview:self.studioGenderFemaleButton];
    [genderPillsStack addArrangedSubview:self.studioGenderUndefinedButton];

    UIStackView *cardStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        header,
        genderTitleLabel,
        genderPillsStack,
        self.petFormView
    ]];
    cardStack.translatesAutoresizingMaskIntoConstraints = NO;
    cardStack.axis = UILayoutConstraintAxisVertical;
    cardStack.spacing = 12.0;
    [card addSubview:cardStack];

    [NSLayoutConstraint activateConstraints:@[
        [genderPillsStack.heightAnchor constraintEqualToConstant:48.0],
        [cardStack.topAnchor constraintEqualToAnchor:card.topAnchor constant:16.0],
        [cardStack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [cardStack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],
        [cardStack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16.0]
    ]];

    [self pp_syncGenderButtonsState];
    return card;
}

- (UIButton *)pp_createGenderButtonWithTitle:(NSString *)title symbol:(NSString *)symbol tag:(NSInteger)tag {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.translatesAutoresizingMaskIntoConstraints = NO;
    btn.tag = tag;
    btn.layer.cornerRadius = 12.0;
    btn.layer.cornerCurve = kCACornerCurveContinuous;
    btn.layer.borderWidth = 0.8;

    [btn setTitle:title forState:UIControlStateNormal];
    btn.titleLabel.font = PPAdScaledFont([GM boldFontWithSize:13.0] ?: [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold], UIFontTextStyleSubheadline);
    btn.titleLabel.adjustsFontForContentSizeCategory = YES;

    UIImageSymbolConfiguration *symConfig = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold];
    UIImage *img = [UIImage systemImageNamed:symbol withConfiguration:symConfig];
    [btn setImage:[img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
    btn.imageEdgeInsets = UIEdgeInsetsMake(0, Language.isRTL ? 6 : -6, 0, Language.isRTL ? -6 : 6);

    [btn addTarget:self action:@selector(pp_handleGenderButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)pp_syncGenderButtonsState {
    if (!self.studioGenderMaleButton || !self.studioGenderFemaleButton || !self.studioGenderUndefinedButton) return;
    NSString *gender = self.adModel.gender;
    BOOL isMale = [gender isEqualToString:PPAdGenderValueMale];
    BOOL isFemale = [gender isEqualToString:PPAdGenderValueFemale];
    BOOL isUndefined = [gender isEqualToString:PPAdGenderValueUndefined] || (!isMale && !isFemale);

    NSArray<UIButton *> *buttons = @[self.studioGenderMaleButton, self.studioGenderFemaleButton, self.studioGenderUndefinedButton];
    NSArray<NSNumber *> *selectedStates = @[@(isMale), @(isFemale), @(isUndefined)];
    [buttons enumerateObjectsUsingBlock:^(UIButton *button, NSUInteger index, BOOL *stop) {
        BOOL selected = selectedStates[index].boolValue;
        button.backgroundColor = selected ? PPAdFormAccentColor() : PPAdFormMutedSurfaceColor();
        button.layer.borderColor = PPAdFormBorderColor().CGColor;
        button.layer.borderWidth = selected ? 0.0 : 1.0;
        [button setTitleColor:selected ? UIColor.whiteColor : PPAdFormPrimaryTextColor() forState:UIControlStateNormal];
        button.tintColor = selected ? UIColor.whiteColor : PPAdFormPrimaryTextColor();
        button.accessibilityTraits = selected ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    }];
}

- (void)pp_handleGenderButtonTapped:(UIButton *)sender {
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic impactOccurred];

    if (sender == self.studioGenderMaleButton) {
        [self pp_applyGenderSelectionToAdModel:PPAdGenderValueMale];
    } else if (sender == self.studioGenderFemaleButton) {
        [self pp_applyGenderSelectionToAdModel:PPAdGenderValueFemale];
    } else {
        [self pp_applyGenderSelectionToAdModel:PPAdGenderValueUndefined];
    }

    self.hasUserModifiedForm = YES;
    [self pp_syncGenderButtonsState];
    [self pp_updateStudioReadinessRadarAnimated:YES];
}

- (UIView *)pp_buildListingCardView {
    UIView *card = [self pp_createStudioCardContainer];
    self.studioListingCardView = card;
    card.accessibilityIdentifier = @"addNewAd.listingSection";

    UIView *header = [self pp_createStudioCardHeaderWithIcon:@"tag.fill"
                                                   iconColor:PPAdFormAccentColor()
        iconBgColor:[PPAdFormAccentColor() colorWithAlphaComponent:0.10]
                                                       title:[self pp_localizedStringForKey:@"ad_listing_details_title" fallback:@"Listing details"]
                                                    subtitle:[self pp_localizedStringForKey:@"ad_listing_details_subtitle" fallback:@"Set the title, price, pickup area, and description."]
                                                trailingView:nil];

    UIStackView *cardStack = [[UIStackView alloc] initWithArrangedSubviews:@[header, self.listingFormView]];
    cardStack.translatesAutoresizingMaskIntoConstraints = NO;
    cardStack.axis = UILayoutConstraintAxisVertical;
    cardStack.spacing = 14.0;
    [card addSubview:cardStack];

    [NSLayoutConstraint activateConstraints:@[
        [cardStack.topAnchor constraintEqualToAnchor:card.topAnchor constant:16.0],
        [cardStack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [cardStack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],
        [cardStack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16.0]
    ]];

    return card;
}

- (UIView *)pp_buildComposerWorkspaceWithSections:(NSArray<UIView *> *)sections {
    UIView *workspace = [[UIView alloc] init];
    workspace.translatesAutoresizingMaskIntoConstraints = NO;
    workspace.backgroundColor = [self pp_adSurfaceColor];
    workspace.layer.cornerRadius = 24.0;
    workspace.layer.cornerCurve = kCACornerCurveContinuous;
    workspace.layer.borderWidth = 1.0;
    workspace.layer.borderColor = [self pp_adSurfaceBorderColor].CGColor;
    workspace.layer.shadowOpacity = 0.0;
    workspace.clipsToBounds = YES;
    workspace.accessibilityIdentifier = @"addNewAd.composerWorkspace";

    UIStackView *sectionStack = [[UIStackView alloc] init];
    sectionStack.translatesAutoresizingMaskIntoConstraints = NO;
    sectionStack.axis = UILayoutConstraintAxisVertical;
    sectionStack.alignment = UIStackViewAlignmentFill;
    sectionStack.distribution = UIStackViewDistributionFill;
    sectionStack.spacing = 0.0;
    sectionStack.semanticContentAttribute = PPAdCurrentSemanticAttribute();

    [sections enumerateObjectsUsingBlock:^(UIView *section, NSUInteger index, BOOL *stop) {
        if (![section isKindOfClass:UIView.class]) return;
        [sectionStack addArrangedSubview:section];

        if (index + 1 < sections.count) {
            UIView *separatorContainer = [[UIView alloc] init];
            separatorContainer.translatesAutoresizingMaskIntoConstraints = NO;
            UIView *separator = [[UIView alloc] init];
            separator.translatesAutoresizingMaskIntoConstraints = NO;
            separator.backgroundColor = UIColor.ppSurfaceBorder ?: UIColor.separatorColor;
            [separatorContainer addSubview:separator];
            [NSLayoutConstraint activateConstraints:@[
                [separatorContainer.heightAnchor constraintEqualToConstant:1.0],
                [separator.leadingAnchor constraintEqualToAnchor:separatorContainer.leadingAnchor constant:16.0],
                [separator.trailingAnchor constraintEqualToAnchor:separatorContainer.trailingAnchor constant:-16.0],
                [separator.topAnchor constraintEqualToAnchor:separatorContainer.topAnchor],
                [separator.bottomAnchor constraintEqualToAnchor:separatorContainer.bottomAnchor]
            ]];
            [sectionStack addArrangedSubview:separatorContainer];
        }
    }];

    [workspace addSubview:sectionStack];
    [NSLayoutConstraint activateConstraints:@[
        [sectionStack.topAnchor constraintEqualToAnchor:workspace.topAnchor],
        [sectionStack.leadingAnchor constraintEqualToAnchor:workspace.leadingAnchor],
        [sectionStack.trailingAnchor constraintEqualToAnchor:workspace.trailingAnchor],
        [sectionStack.bottomAnchor constraintEqualToAnchor:workspace.bottomAnchor]
    ]];
    self.studioComposerWorkspaceView = workspace;
    return workspace;
}

- (void)pp_publishButtonTouchDown:(UIButton *)button {
    button.backgroundColor = UIColor.ppPressedAction ?: PPAdFormAccentColor();
}

- (void)pp_publishButtonTouchUp:(UIButton *)button {
    button.backgroundColor = PPAdFormAccentColor();
}

- (void)pp_setupFloatingActionDock {
    if (self.studioFloatingDockView) {
        [self.studioFloatingDockView removeFromSuperview];
        self.studioFloatingDockView = nil;
    }

    UIView *dock = [[UIView alloc] init];
    dock.translatesAutoresizingMaskIntoConstraints = NO;
    dock.backgroundColor = [self pp_adSurfaceColor];
    dock.accessibilityIdentifier = @"addNewAd.publishDock";
    [self.view addSubview:dock];
    self.studioFloatingDockView = dock;

    UIView *topLine = [[UIView alloc] init];
    topLine.translatesAutoresizingMaskIntoConstraints = NO;
    topLine.backgroundColor = [self pp_adSurfaceBorderColor];
    [dock addSubview:topLine];

    UIButton *publishButton = [UIButton buttonWithType:UIButtonTypeCustom];
    publishButton.translatesAutoresizingMaskIntoConstraints = NO;
    [dock addSubview:publishButton];
    publishButton.accessibilityIdentifier = @"addNewAd.publishButton";
    publishButton.backgroundColor = PPAdFormAccentColor();
    publishButton.layer.cornerRadius = 16.0;
    publishButton.layer.cornerCurve = kCACornerCurveContinuous;
    publishButton.clipsToBounds = YES;
    publishButton.adjustsImageWhenHighlighted = NO;
    publishButton.contentEdgeInsets = UIEdgeInsetsMake(0.0, 18.0, 0.0, 18.0);
    publishButton.titleLabel.font = PPAdScaledFont([GM boldFontWithSize:16.0] ?: [UIFont systemFontOfSize:16.0 weight:UIFontWeightBold], UIFontTextStyleHeadline);
    publishButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    publishButton.titleLabel.adjustsFontSizeToFitWidth = YES;
    publishButton.titleLabel.minimumScaleFactor = 0.85;
    publishButton.titleLabel.textAlignment = NSTextAlignmentCenter;
    [publishButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    publishButton.tintColor = UIColor.whiteColor;
    [publishButton addTarget:self action:@selector(saveFormData:) forControlEvents:UIControlEventTouchUpInside];
    [publishButton addTarget:self action:@selector(pp_publishButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [publishButton addTarget:self action:@selector(pp_publishButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    self.studioDockHeroButton = publishButton;

    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    spinner.translatesAutoresizingMaskIntoConstraints = NO;
    spinner.color = UIColor.whiteColor;
    spinner.hidesWhenStopped = YES;
    spinner.accessibilityElementsHidden = YES;
    [publishButton addSubview:spinner];
    self.studioDockSpinner = spinner;

    [self pp_refreshFloatingDockLocalization];

    [NSLayoutConstraint activateConstraints:@[
        [dock.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [dock.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [dock.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [topLine.topAnchor constraintEqualToAnchor:dock.topAnchor],
        [topLine.leadingAnchor constraintEqualToAnchor:dock.leadingAnchor],
        [topLine.trailingAnchor constraintEqualToAnchor:dock.trailingAnchor],
        [topLine.heightAnchor constraintEqualToConstant:1.0],

        [publishButton.leadingAnchor constraintEqualToAnchor:dock.leadingAnchor constant:18.0],
        [publishButton.trailingAnchor constraintEqualToAnchor:dock.trailingAnchor constant:-18.0],
        [publishButton.topAnchor constraintEqualToAnchor:dock.topAnchor constant:12.0],
        [publishButton.heightAnchor constraintEqualToConstant:54.0],
        [publishButton.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-12.0],

        [spinner.trailingAnchor constraintEqualToAnchor:publishButton.trailingAnchor constant:-16.0],
        [spinner.centerYAnchor constraintEqualToAnchor:publishButton.centerYAnchor]
    ]];

    // Hidden by default until completeness reaches 100%.
    self.studioPublishDockVisible = NO;
    self.studioDidInitializePublishDockState = YES;
    dock.hidden = YES;
    dock.alpha = 0.0;
    dock.userInteractionEnabled = NO;
    dock.accessibilityElementsHidden = YES;
    dock.transform = [self pp_hiddenPublishDockTransform];
}

- (void)pp_refreshFloatingDockLocalization {
    UIButton *publishButton = self.studioDockHeroButton;
    if (!publishButton) return;

    self.studioFloatingDockView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    publishButton.semanticContentAttribute = PPAdCurrentSemanticAttribute();

    NSString *title = (self.mode == AdEditorModeEdit)
        ? [self pp_localizedStringForKey:@"ad_save_changes" fallback:@"Save changes"]
        : [self pp_localizedStringForKey:@"ad_publish" fallback:@"Publish ad"];
    [publishButton setTitle:title forState:UIControlStateNormal];

    if (!self.isSubmittingAd) {
        UIImageSymbolConfiguration *symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
        NSString *symbolName = (self.mode == AdEditorModeEdit) ? @"checkmark" : @"paperplane.fill";
        [publishButton setImage:[UIImage systemImageNamed:symbolName withConfiguration:symbolConfig] forState:UIControlStateNormal];
    }
    publishButton.imageEdgeInsets = UIEdgeInsetsMake(0.0, Language.isRTL ? 8.0 : -8.0, 0.0, Language.isRTL ? -8.0 : 8.0);
    publishButton.accessibilityLabel = title;
    publishButton.accessibilityHint = [self pp_localizedStringForKey:@"ad_publish_accessibility_hint" fallback:@"Publish the pet ad after completing the required details."];
}

- (CGAffineTransform)pp_hiddenPublishDockTransform {
    CGFloat dockHeight = CGRectGetHeight(self.studioFloatingDockView.bounds);
    if (dockHeight < 78.0) {
        dockHeight = 78.0 + self.view.safeAreaInsets.bottom;
    }
    return CGAffineTransformMakeTranslation(0.0, dockHeight + 20.0);
}

- (void)pp_updateScrollViewBottomInsetAnimated:(BOOL)animated {
    if (!self.scrollView) return;

    CGFloat dockHeight = 0.0;
    if (self.studioPublishDockVisible) {
        dockHeight = CGRectGetHeight(self.studioFloatingDockView.bounds);
        if (dockHeight < 78.0) {
            dockHeight = 78.0 + self.view.safeAreaInsets.bottom;
        }
    }
    CGFloat bottomObstacle = MAX(self.activeKeyboardOverlapHeight, dockHeight);
    CGFloat bottomInset = bottomObstacle + 24.0;
    UIEdgeInsets targetInsets = UIEdgeInsetsMake(6.0, 0.0, bottomInset, 0.0);
    if (UIEdgeInsetsEqualToEdgeInsets(self.scrollView.contentInset, targetInsets)) {
        return;
    }

    void (^applyInsets)(void) = ^{
        self.scrollView.contentInset = targetInsets;
        self.scrollView.scrollIndicatorInsets = targetInsets;
    };

    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.28
                              delay:0.0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseInOut
                         animations:applyInsets
                         completion:nil];
    } else {
        applyInsets();
    }
}

- (void)pp_setPublishDockVisible:(BOOL)visible animated:(BOOL)animated {
    UIView *dock = self.studioFloatingDockView;
    if (!dock) return;

    if (self.studioDidInitializePublishDockState && self.studioPublishDockVisible == visible) {
        if (!visible && dock.hidden) {
            dock.transform = [self pp_hiddenPublishDockTransform];
        }
        return;
    }

    self.studioDidInitializePublishDockState = YES;
    self.studioPublishDockVisible = visible;
    NSUInteger generation = ++self.studioDockVisibilityAnimationGeneration;

    dock.userInteractionEnabled = visible;
    dock.accessibilityElementsHidden = !visible;
    [self pp_updateScrollViewBottomInsetAnimated:animated];

    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();

    if (visible) {
        BOOL wasHidden = dock.hidden;
        dock.hidden = NO;
        [self.view bringSubviewToFront:dock];
        if (self.uploadProgressOverlay && !self.uploadProgressOverlay.hidden) {
            [self.view bringSubviewToFront:self.uploadProgressOverlay];
        }

        if (!animated) {
            dock.transform = CGAffineTransformIdentity;
            dock.alpha = 1.0;
            return;
        }

        if (reduceMotion) {
            dock.transform = CGAffineTransformIdentity;
            if (wasHidden) dock.alpha = 0.0;
            [UIView animateWithDuration:0.18
                                  delay:0.0
                                options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                             animations:^{
                dock.alpha = 1.0;
            } completion:nil];
            return;
        }

        if (wasHidden) {
            [self.view layoutIfNeeded];
            dock.transform = [self pp_hiddenPublishDockTransform];
            dock.alpha = 0.0;
        }
        [UIView animateWithDuration:0.38
                              delay:0.0
             usingSpringWithDamping:0.86
              initialSpringVelocity:0.25
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            dock.transform = CGAffineTransformIdentity;
            dock.alpha = 1.0;
        } completion:nil];
    } else {
        if (!animated) {
            dock.transform = [self pp_hiddenPublishDockTransform];
            dock.alpha = 0.0;
            dock.hidden = YES;
            return;
        }

        CGAffineTransform hiddenTransform = reduceMotion ? CGAffineTransformIdentity : [self pp_hiddenPublishDockTransform];
        NSTimeInterval duration = reduceMotion ? 0.18 : 0.26;
        [UIView animateWithDuration:duration
                              delay:0.0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseInOut
                         animations:^{
            dock.transform = hiddenTransform;
            dock.alpha = 0.0;
        } completion:^(BOOL finished) {
            (void)finished;
            if (self.studioDockVisibilityAnimationGeneration == generation && !self.studioPublishDockVisible) {
                dock.hidden = YES;
            }
        }];
    }
}

- (NSInteger)pp_calculateReadinessPercentage {
    NSInteger completedRequirements = 0;
    NSString *trimmedTitle = [PPSafeString(self.adModel.adTitle) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *trimmedDesc = [PPSafeString(self.adModel.adDescription) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    // Media is required on create; editing an existing listing may retain its current media.
    if (self.mode == AdEditorModeEdit || [self safeMediaOutputCount] > 0) completedRequirements += 1;
    if (self.adModel.category > 0) completedRequirements += 1;
    if (self.adModel.subcategory > 0) completedRequirements += 1;
    if (self.adModel.petAgeMonths != nil && self.adModel.petAgeMonths.integerValue > 0) completedRequirements += 1;
    if (trimmedTitle.length > 0) completedRequirements += 1;
    if (self.adModel.price.doubleValue > 0.0) completedRequirements += 1;
    if (self.hasSelectedAdCoordinate && PPIsValidAdCoordinate(self.selectedAdCoordinate)) completedRequirements += 1;
    if (trimmedDesc.length > 0) completedRequirements += 1;
    return (completedRequirements * 100) / 8;
}

- (BOOL)pp_isListingReadyToPublish {
    return [self pp_calculateReadinessPercentage] >= 100;
}

- (NSString *)pp_currentReadinessAdvice {
    NSString *trimmedTitle = [PPSafeString(self.adModel.adTitle) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *trimmedDesc = [PPSafeString(self.adModel.adDescription) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (self.mode != AdEditorModeEdit && [self safeMediaOutputCount] == 0) {
        return [self pp_localizedStringForKey:@"ad_advice_add_photo" fallback:@"Add a clear photo of your pet."];
    }
    if (self.adModel.category <= 0) {
        return [self pp_localizedStringForKey:@"ad_advice_select_species" fallback:@"Choose the pet species."];
    }
    if (self.adModel.subcategory <= 0) {
        return [self pp_localizedStringForKey:@"ad_advice_select_breed" fallback:@"Choose the pet breed."];
    }
    if (self.adModel.petAgeMonths == nil || self.adModel.petAgeMonths.integerValue <= 0) {
        return [self pp_localizedStringForKey:@"ad_advice_enter_age" fallback:@"Enter the pet's age in months."];
    }
    if (trimmedTitle.length == 0) {
        return [self pp_localizedStringForKey:@"ad_advice_enter_title" fallback:@"Add a clear listing title."];
    }
    if (self.adModel.price.doubleValue <= 0.0) {
        return [self pp_localizedStringForKey:@"ad_advice_enter_price" fallback:@"Enter a price greater than zero."];
    }
    if (!self.hasSelectedAdCoordinate || !PPIsValidAdCoordinate(self.selectedAdCoordinate)) {
        return [self pp_localizedStringForKey:@"ad_advice_select_location" fallback:@"Choose a valid location on the map."];
    }
    if (trimmedDesc.length == 0) {
        return [self pp_localizedStringForKey:@"ad_advice_enter_description" fallback:@"Add a short description of your pet."];
    }
    return [self pp_localizedStringForKey:@"ad_advice_complete" fallback:@"All required details are complete."];
}

- (void)pp_updateStudioReadinessRadarAnimated:(BOOL)animated {
    NSInteger percentage = [self pp_calculateReadinessPercentage];
    BOOL isComplete = percentage >= 100;
    CGFloat progress = (CGFloat)percentage / 100.0;
    BOOL shouldAnimate = animated && !UIAccessibilityIsReduceMotionEnabled();

    if (self.studioReadinessProgressView) {
        self.studioReadinessProgressView.progressTintColor = isComplete ? UIColor.systemGreenColor : PPAdFormAccentColor();
        [self.studioReadinessProgressView setProgress:progress animated:shouldAnimate];
    }

    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    formatter.numberStyle = NSNumberFormatterPercentStyle;
    formatter.maximumFractionDigits = 0;
    formatter.locale = [NSLocale localeWithLocaleIdentifier:(Language.isRTL ? @"ar" : @"en")];
    NSString *percentText = [formatter stringFromNumber:@(progress)] ?: [NSString stringWithFormat:@"%ld%%", (long)percentage];

    self.studioReadinessPercentLabel.text = percentText;
    self.studioReadinessPercentLabel.textColor = isComplete ? UIColor.systemGreenColor : PPAdFormAccentColor();
    self.studioRadarAdviceLabel.text = [self pp_currentReadinessAdvice];
    self.studioRadarAdviceLabel.textColor = isComplete ? UIColor.systemGreenColor : (UIColor.ppTextSecondary ?: UIColor.secondaryLabelColor);
    self.studioReadinessProgressView.accessibilityValue = percentText;

    BOOL shouldShowPublishDock = (isComplete && !self.isPrefillInProgress) || self.isSubmittingAd;
    [self pp_setPublishDockVisible:shouldShowPublishDock animated:animated];
    [self pp_setSubmitEnabled:(isComplete && !self.isSubmittingAd && !self.isPrefillInProgress)];
}

- (void)pp_rebuildFormFields {
    if (!self.contentStack) return;

    for (UIView *v in self.contentStack.arrangedSubviews) {
        [v removeFromSuperview];
    }

    __weak typeof(self) weakSelf = self;
    PPFormStyle *style = [self pp_adFormStyle];

    // Build Form Views: Species and Breed sit side-by-side in one row (reflowing vertically at Accessibility text sizes).
    PPFormStyle *pairStyle = [style copy];
    BOOL isAccessibilityTextSize = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    pairStyle.layoutAxis = isAccessibilityTextSize ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    pairStyle.stackSpacing = 12.0;
    self.basicFormView = [[PPFormEngineView alloc] initWithStyle:pairStyle];
    self.basicFormView.accessibilityIdentifier = @"addNewAd.speciesBreedRow";
    self.petFormView = [[PPFormEngineView alloc] initWithStyle:style];
    self.listingFormView = [[PPFormEngineView alloc] initWithStyle:style];

    // 1. Basic fields (species & breed pickers side-by-side)
    PPFormFieldConfig *catField = [PPFormFieldConfig fieldWithIdentifier:kcategory
                                                                  title:[self pp_localizedStringForKey:@"ad_species_field_title" fallback:@"Species"]
                                                            placeholder:[self pp_localizedStringForKey:@"ad_select_species" fallback:@"Select Species"]
                                                              inputType:PPFormInputTypePicker];
    catField.required = YES;
    catField.pickerTapBlock = ^(PPFormFieldConfig *config, PPFormFieldRowView *row) {
        (void)row;
        [weakSelf pp_presentMainCategoryPickerForConfig:config];
    };

    PPFormFieldConfig *subField = [PPFormFieldConfig fieldWithIdentifier:ksubcategory
                                                                  title:[self pp_localizedStringForKey:@"Breed" fallback:@"Breed"]
                                                            placeholder:[self pp_localizedStringForKey:@"ad_select_breed" fallback:@"Select Breed"]
                                                              inputType:PPFormInputTypePicker];
    subField.required = YES;
    subField.pickerTapBlock = ^(PPFormFieldConfig *config, PPFormFieldRowView *row) {
        (void)row;
        [weakSelf pp_presentSubCategoryPickerForConfig:config];
    };

    if (self.selectedMainKind) {
        weakSelf.selectedKind = self.selectedMainKind;
        weakSelf.adModel.category = self.selectedMainKind.ID;
        catField.value = [self pp_localizedKindDisplayName:self.selectedMainKind];
        catField.enabled = NO;
        subField.enabled = (self.selectedMainKind.SubKindsArray.count > 0);
    } else if (self.selectedKind) {
        catField.value = [self pp_localizedKindDisplayName:self.selectedKind];
        subField.enabled = (self.selectedKind.SubKindsArray.count > 0);
    } else {
        subField.enabled = NO;
    }

    if (self.adModel.subcategory > 0 && self.selectedKind) {
        SubKindModel *sub = [self.selectedKind subKindForID:self.adModel.subcategory];
        if (!sub) {
            for (SubKindModel *s in self.selectedKind.SubKindsArray) {
                if (s.ID == self.adModel.subcategory) { sub = s; break; }
            }
        }
        if (sub) {
            subField.value = [self pp_localizedSubKindDisplayName:sub];
        }
    }

    [self.basicFormView setFields:@[catField, subField]];
    [self.basicFormView rowForIdentifier:kcategory].accessibilityIdentifier = @"addNewAd.speciesPicker";
    [self.basicFormView rowForIdentifier:ksubcategory].accessibilityIdentifier = @"addNewAd.breedPicker";

    // 2. Pet detail fields (age)
    PPFormFieldConfig *ageField = [PPFormFieldConfig fieldWithIdentifier:kpetAge
                                                                   title:[self pp_localizedStringForKey:@"age_months" fallback:@"Age (months)"]
                                                             placeholder:[self pp_localizedStringForKey:@"enter_pet_age_in_months" fallback:@"Enter pet age in months"]
                                                               inputType:PPFormInputTypeNumber];
    ageField.required = YES;
    ageField.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        (void)config;
        weakSelf.adModel.petAgeMonths = value.length > 0 ? @(value.integerValue) : nil;
        if (!weakSelf.isHydratingFormData) weakSelf.hasUserModifiedForm = YES;
        [weakSelf pp_updateStudioReadinessRadarAnimated:YES];
    };
    if (self.adModel.petAgeMonths) {
        ageField.value = [NSString stringWithFormat:@"%@", self.adModel.petAgeMonths];
    }
    [self.petFormView setFields:@[ageField]];

    // 3. Listing detail fields (title, price, location, desc)
    PPFormFieldConfig *titleField = [PPFormFieldConfig fieldWithIdentifier:@"adTitle"
                                                                    title:[self pp_localizedStringForKey:@"ad_title_field" fallback:@"Listing title"]
                                                              placeholder:[self pp_localizedStringForKey:@"ad_title_placeholder" fallback:@"Enter a clear, concise title"]
                                                                inputType:PPFormInputTypeText];
    titleField.required = YES;
    titleField.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        (void)config;
        weakSelf.adModel.adTitle = value;
        if (!weakSelf.isHydratingFormData) weakSelf.hasUserModifiedForm = YES;
        [weakSelf pp_updateStudioReadinessRadarAnimated:YES];
    };
    if (self.adModel.adTitle.length > 0) {
        titleField.value = self.adModel.adTitle;
    }

    PPFormFieldConfig *priceField = [PPFormFieldConfig fieldWithIdentifier:kprice
                                                                    title:[self pp_localizedStringForKey:@"ad_price_qar_title" fallback:@"Price (QAR)"]
                                                              placeholder:[self pp_localizedStringForKey:@"ad_price_placeholder" fallback:@"Enter price"]
                                                                inputType:PPFormInputTypeNumber];
    priceField.keyboardType = UIKeyboardTypeDecimalPad;
    priceField.required = YES;
    priceField.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        weakSelf.adModel.price = [GM moneyNumberFromInput:value];
        if (!weakSelf.isHydratingFormData) weakSelf.hasUserModifiedForm = YES;
        [weakSelf pp_updateStudioReadinessRadarAnimated:YES];
    };
    if (self.adModel.price) {
        priceField.value = [NSString stringWithFormat:@"%@", self.adModel.price];
    }

    PPFormFieldConfig *locationField = [PPFormFieldConfig fieldWithIdentifier:kadLocation
                                                                        title:[self pp_localizedStringForKey:@"adLocation" fallback:@"Location"]
                                                                  placeholder:[self pp_localizedStringForKey:@"select_location" fallback:@"Select location on map"]
                                                                    inputType:PPFormInputTypePicker];
    locationField.required = YES;
    locationField.pickerTapBlock = ^(PPFormFieldConfig *config, PPFormFieldRowView *row) {
        [weakSelf pp_presentAdLocationPicker];
    };
    if (self.selectedAdLocationName.length > 0) {
        locationField.value = self.selectedAdLocationName;
    }

    PPFormFieldConfig *descField = [PPFormFieldConfig fieldWithIdentifier:kdesc
                                                                   title:[self pp_localizedStringForKey:@"ad_description_title" fallback:@"Listing description"]
                                                             placeholder:[self pp_localizedStringForKey:@"ad_description_placeholder" fallback:@"Share clear details about your pet, health status, and vaccinations..."]
                                                               inputType:PPFormInputTypeTextView];
    descField.required = YES;
    descField.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        weakSelf.adModel.adDescription = value;
        if (!weakSelf.isHydratingFormData) weakSelf.hasUserModifiedForm = YES;
        [weakSelf pp_updateStudioReadinessRadarAnimated:YES];
    };
    if (self.adModel.adDescription.length > 0) {
        descField.value = self.adModel.adDescription;
    }

    [self.listingFormView setFields:@[titleField, priceField, locationField, descField]];

    // One continuous editor: media, pet identity, pet details and listing information
    // share a single semantic surface. The existing form engines remain the field owners.
    UIView *mediaSection = [self pp_buildMediaStudioCardView];
    UIView *identitySection = [self pp_buildCategoryCardView];
    UIView *detailsSection = [self pp_buildAppearanceCardView];
    UIView *listingSection = [self pp_buildListingCardView];

    [self.contentStack addArrangedSubview:[self pp_buildComposerWorkspaceWithSections:@[
        mediaSection, identitySection, detailsSection, listingSection
    ]]];

    UIView *bottomSpacer = [[UIView alloc] init];
    bottomSpacer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentStack addArrangedSubview:bottomSpacer];
    [NSLayoutConstraint activateConstraints:@[
        [bottomSpacer.heightAnchor constraintEqualToConstant:10.0]
    ]];

    [self pp_updateStudioReadinessRadarAnimated:NO];
}

#pragma mark - Prefill when Editing

- (void)configureForEditingIfNeeded {
    if (self.mode != AdEditorModeEdit || !self.editingAd) return;

    self.adModel =
    [[PetAd alloc] initWithDictionary:[self.editingAd toFirestoreDictionary]
                            documentID:self.editingAd.adID];
    self.adModel.adID = self.editingAd.adID;
    self.adModel.ownerID = self.editingAd.ownerID;
    self.adModel.postedDate = self.editingAd.postedDate;

    if (self.adModel.status == 0) {
        self.adModel.status = self.editingAd.status;
    }

    MainKindsModel *kind = [MKM mainKindForID:self.adModel.category];
    if (kind) {
        self.selectedKind = kind;
    }

    NSString *prefillLocation = self.adModel.locationName;
    if (prefillLocation.length == 0 && self.adModel.adLocation > 0) {
        prefillLocation = [CitiesManager.shared cityNameForID:self.adModel.adLocation];
    }
    self.selectedAdLocationName = prefillLocation;
    self.selectedAdCoordinate = CLLocationCoordinate2DMake(self.adModel.latitude, self.adModel.longitude);
    self.hasSelectedAdCoordinate = PPIsValidAdCoordinate(self.selectedAdCoordinate);

    [self pp_rebuildFormFields];
    [self pp_syncGenderButtonsState];
    [self pp_refreshStudioMediaThumbnails];
    [self pp_updateStudioReadinessRadarAnimated:NO];

    self.didMutateMediaAfterPrefill = NO;
    [self pp_setSubmitEnabled:NO];
    [self prefillPhotosForEdit];
}

- (void)showPopupPreview:(UIImage *)image {
}

#pragma mark - Search Metadata

- (void)prepareSearchMetadataForAd:(PetAd *)ad {
    ad.name_lowercase = ad.adTitle.lowercaseString ?: @"";
    NSMutableSet *keys = [NSMutableSet set];

    if (ad.adTitle.length) {
        [[ad.adTitle.lowercaseString componentsSeparatedByCharactersInSet:
          NSCharacterSet.whitespaceAndNewlineCharacterSet]
         enumerateObjectsUsingBlock:^(NSString *obj, NSUInteger idx, BOOL *stop) {
            if (obj.length > 1) [keys addObject:obj];
        }];
    }

    SubKindModel *subKind = [self.selectedKind subKindForID:self.adModel.subcategory];
    if (subKind.SubKindName.length) {
        NSString *sub = [subKind.SubKindName lowercaseString];
        if (sub.length) [keys addObject:sub];
    }

    if (self.selectedKind.KindName.length) {
        [keys addObject:self.selectedKind.KindName.lowercaseString];
    }

    ad.keywords = keys.allObjects;
}

- (void)setBackAndCorners
{
    self.view.layer.cornerRadius = 0.0;
    self.view.clipsToBounds = NO;
    self.view.backgroundColor = [self pp_adCanvasColor];
    self.scrollView.backgroundColor = UIColor.clearColor;
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    [self pp_updateFormHeroHeaderLayoutIfNeeded];
    [self pp_updateImageCollectionFooterLayoutIfNeeded];
   /*
    if (!self.uploadProgressView) {
        GSIndeterminateProgressView *pv = [[GSIndeterminateProgressView alloc] initWithFrame:CGRectMake(0,  self.navigationController.navigationBar.hx_maxy , self.view.hx_w, 4)];
        pv.progressTintColor = [GM appPrimaryColor];
        pv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
        pv.backgroundColor = [PPColorUtils pp_selectedCellColorFromPrimary]; //UIColor.whiteColor;
        [self.view addSubview:pv];
        self.uploadProgressView = pv;
    }
    */
}





-(void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];

    self.scrollView.alpha = 1;

    if (self.backgroundGlowViewTop.layer.sublayers.firstObject) {
        self.backgroundGlowViewTop.layer.sublayers.firstObject.frame = self.backgroundGlowViewTop.bounds;
    }
    if (self.studioFloatingDockView) {
        [self.view bringSubviewToFront:self.studioFloatingDockView];
        if (!self.studioPublishDockVisible && self.studioFloatingDockView.hidden) {
            self.studioFloatingDockView.transform = [self pp_hiddenPublishDockTransform];
        }
        [self pp_updateScrollViewBottomInsetAnimated:NO];
    }
    if (self.uploadProgressOverlay) {
        [self.view bringSubviewToFront:self.uploadProgressOverlay];
    }
}

- (void)pp_updateFormHeroHeaderLayoutIfNeeded
{
    if (!self.formHeroContainerView) {
        return;
    }

    CGFloat fullWidth = CGRectGetWidth(self.scrollView.bounds);
    if (fullWidth <= 0.0) {
        fullWidth = CGRectGetWidth(self.view.bounds);
    }
    if (fullWidth <= 0.0) {
        return;
    }

    CGFloat targetHeight = [self pp_formHeroHeaderHeightForWidth:fullWidth];

    if (fabs(self.lastAppliedFormHeroHeaderHeight - targetHeight) > 0.5 ||
        fabs(self.lastAppliedFormHeroHeaderWidth - fullWidth) > 0.5) {
        self.lastAppliedFormHeroHeaderHeight = targetHeight;
        self.lastAppliedFormHeroHeaderWidth = fullWidth;
        CGRect headerFrame = self.formHeroContainerView.frame;
        headerFrame.size.height = targetHeight;
        headerFrame.origin.x = 0.0;
        headerFrame.origin.y = 0.0;
        headerFrame.size.width = fullWidth;
        self.formHeroContainerView.frame = headerFrame;
        // Hero is now managed by contentStack in pp_rebuildFormFields
    }
}

- (void)saveFormData:(UIBarButtonItem *)sender {
    if (self.isSubmittingAd) {
        return;
    }

    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];

    if (self.mode == AdEditorModeEdit && self.isPrefillInProgress) {
        NSString *title = [self pp_localizedStringForKey:@"loading_images" fallback:@"Loading images..."];
        NSString *subtitle = [self pp_localizedStringForKey:@"please_wait_prefill"
                                                    fallback:@"Please wait until images finish loading."];
        [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
        return;
    }

    if (self.mode == AdEditorModeEdit) {
        [self updateAdFlow];
    } else {
        [self createAdFlow];
    }
    
}


#pragma mark - Submit flows
#pragma mark - Unified Submit Handler
- (void)pp_handleAdSubmitIsEditing:(BOOL)isEditing {
    if (self.isSubmittingAd) {
        return;
    }
    [PPHUD dismiss];

    if (isEditing && self.isPrefillInProgress) {
        NSString *title = [self pp_localizedStringForKey:@"loading_images" fallback:@"Loading images..."];
        NSString *subtitle = [self pp_localizedStringForKey:@"please_wait_prefill"
                                                    fallback:@"Please wait until images finish loading."];
        [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
        return;
    }

    if (self.adModel.category <= 0) {
        NSString *title = [self pp_localizedStringForKey:@"error" fallback:@"Error"];
        NSString *subtitle = [self pp_localizedStringForKey:@"ad_advice_select_species"
                                                    fallback:@"Choose the pet species."];
        PPFormFieldRowView *speciesRow = [self.basicFormView rowForIdentifier:kcategory];
        [self pp_animateInvalidFormRow:speciesRow];
        [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
        return;
    }

    BOOL basicValid = [self.basicFormView validate];
    BOOL petValid = [self.petFormView validate];
    BOOL listingValid = [self.listingFormView validate];
    if (!(basicValid && petValid && listingValid)) {
        [self highlightErrors:@[]];
        return;
    }

    // 1b – Custom field-level validation
    NSString *priceVal = [self.listingFormView valueForIdentifier:kprice];
    NSString *ageVal = [self.petFormView valueForIdentifier:kpetAge];

    NSNumber *validatedPrice = [GM moneyNumberFromInput:priceVal];
    if (priceVal.length > 0 && (!validatedPrice || validatedPrice.doubleValue <= 0.0)) {
        NSString *title = [self pp_localizedStringForKey:@"error" fallback:@"Error"];
        NSString *subtitle = [self pp_localizedStringForKey:@"validation_price_invalid"
                                                    fallback:@"Please enter a valid price greater than zero."];
        PPFormFieldRowView *priceRow = [self.listingFormView rowForIdentifier:kprice];
        [self pp_animateInvalidFormRow:priceRow];
        [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
        return;
    }

    if (ageVal.length > 0 && ageVal.integerValue <= 0) {
        NSString *title = [self pp_localizedStringForKey:@"error" fallback:@"Error"];
        NSString *subtitle = [self pp_localizedStringForKey:@"validation_age_invalid"
                                                    fallback:@"Please enter a valid age in months."];
        PPFormFieldRowView *ageRow = [self.petFormView rowForIdentifier:kpetAge];
        [self pp_animateInvalidFormRow:ageRow];
        [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
        return;
    }

    if (!isEditing && ![self pp_validateCreateHasAtLeastOneImage]) {
        return;
    }

    if (![self pp_validateAdLocationBeforeSubmit]) {
        return;
    }

    if (![self pp_ensureAuthenticatedSessionForSubmit]) {
        return;
    }

    [self pp_applyGenderSelectionToAdModel:[self fieldForTag:@"isFemale"].value];
    
    // 2️⃣ Prepare the ad model
    if (!isEditing) {
        if (self.createFlowAdID.length == 0) {
            self.createFlowAdID = NSUUID.UUID.UUIDString;
        }
        self.adModel.adID = self.createFlowAdID;
        if (!self.adModel.postedDate) {
            self.adModel.postedDate = NSDate.date;
        }
        self.adModel.ownerID = [self pp_submitOwnerID];

        // 🔥 New production defaults
        self.adModel.status = PetAdStatusActive;
        self.adModel.visibility = PetAdVisibilityPublic;

        self.adModel.favoritesCount = @(0);
        self.adModel.sharesCount = @(0);

        self.adModel.rankScore = @(0);
        self.adModel.priorityScore = @(0);

        self.adModel.isMine = YES;
        self.adModel.isFavorite = NO;
        self.adModel.isApproved = YES;
        self.adModel.isDeleted = NO;
        self.adModel.isBlocked = NO;
    }

    [self prepareSearchMetadataForAd:self.adModel];
    
    // 3️⃣ Upload media + save on server
    [self sendFormDataToServerIsEditing:isEditing];
}
#pragma mark - Create / Update Entry Points
- (void)createAdFlow {
    [self pp_handleAdSubmitIsEditing:NO];
}

- (void)updateAdFlow {
    [self pp_handleAdSubmitIsEditing:YES];
}


- (void)highlightErrors:(NSArray *)errors {
    // Use PPFormEngineView validation highlighting
    [self.basicFormView validate];
    [self.petFormView validate];
    [self.listingFormView validate];
    [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeError];
    NSString *title = [self pp_localizedStringForKey:@"error" fallback:@"Error"];
    NSString *subtitle = [self pp_localizedStringForKey:@"validation_fill_required"
                                                fallback:@"Please fill in all required fields."];
    [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
}

- (void)pp_animateInvalidFormRow:(PPFormFieldRowView *)row
{
    if (!row) return;
    [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeError];
    if (UIAccessibilityIsReduceMotionEnabled()) {
        row.alpha = 0.72;
        [UIView animateWithDuration:0.18 animations:^{
            row.alpha = 1.0;
        }];
        return;
    }

    CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    shake.values = @[@0, @-8, @7, @-5, @4, @0];
    shake.duration = 0.32;
    shake.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [row.layer addAnimation:shake forKey:@"pp.invalidFieldShake"];
}

- (BOOL)pp_validateAdLocationBeforeSubmit
{
    if (!self.hasSelectedAdCoordinate || !PPIsValidAdCoordinate(self.selectedAdCoordinate)) {
        NSString *title = [self pp_localizedStringForKey:@"Location" fallback:@"Location"];
        NSString *subtitle = [self pp_localizedStringForKey:@"location_invalid"
                                                    fallback:@"Please choose a valid location from the map."];
        [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
        return NO;
    }

    self.adModel.latitude = self.selectedAdCoordinate.latitude;
    self.adModel.longitude = self.selectedAdCoordinate.longitude;
    self.adModel.locationName = self.selectedAdLocationName.length
        ? self.selectedAdLocationName
        : ([self fieldForTag:kadLocation].value ?: @"");

    return [self.adModel hasValidGeoLocation];
}


#pragma mark - Submit to Server (Refactored)
- (void)sendFormDataToServerIsEditing:(BOOL)isEditing
{
    NSArray<UIImage *> *imagesToUpload = [self safeMediaOutputArray];
    self.isSubmittingAd = YES;
    [self pp_refreshFormHeroContent];

    [self pp_showUploadIndicatorOnNavBar];
    [self pp_setCircularUploadProgressVisible:YES];
    [self pp_updateCircularUploadProgress:0.0];
    [self pp_setSubmitEnabled:NO];
    [self pp_setMediaLoadingVisible:NO textKey:@"uploading_images" fallback:@"Uploading images..."];

    dispatch_async(dispatch_get_main_queue(), ^{
        self.formDisabled = YES;
        self.scrollView.userInteractionEnabled = NO;
        self.imageCollection.userInteractionEnabled = NO;
    });

    if (isEditing) {
        [self pp_updateExistingAdWithImages:imagesToUpload];
    } else {
        [self pp_createNewAdWithImages:imagesToUpload];
    }
}
- (void)pp_showUploadIndicatorOnNavBar
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.ppOriginalRightItem) {
            self.ppOriginalRightItem = self.navigationItem.rightBarButtonItem;
        }

        self.navigationItem.rightBarButtonItem =
            [self pp_uploadSpinnerBarItem];
    });
}


- (void)pp_createNewAdWithImages:(NSArray<UIImage *> *)images
{
    if (self.adModel.adID.length == 0) {
        [self pp_handleSubmitFailure:[self pp_uploadErrorWithCode:406 description:@"Missing adID before create flow."]];
        return;
    }

    self.adModel.imageItems = @[];
    [self prepareSearchMetadataForAd:self.adModel];

    __weak typeof(self) weakSelf = self;
    [[PetAdManager sharedManager] addPetAd:self.adModel
                                completion:^(NSError *error)
    {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }

        if (error) {
            [self pp_handleSubmitFailure:error];
            return;
        }

        if ([self.imageCollection hasSelectedVideos]) {
            [self pp_uploadReusableMediaForAd:self.adModel
                                   completion:^(PetAd *updatedAd, NSError *uploadError)
            {
                if (uploadError) {
                    [self pp_cleanupFailedCreatedAd:self.adModel originalError:uploadError];
                    return;
                }

                [self prepareSearchMetadataForAd:updatedAd];
                [[PetAdManager sharedManager] updatePetAd:updatedAd
                                               completion:^(NSError *updateError)
                {
                    if (updateError) {
                        [self pp_cleanupFailedCreatedAd:updatedAd originalError:updateError];
                        return;
                    }

                    self.adModel = updatedAd;
                    [self pp_finishCreateSuccess];
                }];
            }];
            return;
        }

        if (images.count == 0) {
            [self pp_finishCreateSuccess];
            return;
        }

        [self uploadUIImages:images
                       forAd:self.adModel
                   completion:^(PetAd *updatedAd, NSError *uploadError)
        {
            if (uploadError) {
                [self pp_cleanupFailedCreatedAd:self.adModel originalError:uploadError];
                return;
            }

            [self prepareSearchMetadataForAd:updatedAd];
            [[PetAdManager sharedManager] updatePetAd:updatedAd
                                           completion:^(NSError *updateError)
            {
                if (updateError) {
                    [self pp_cleanupFailedCreatedAd:updatedAd originalError:updateError];
                    return;
                }

                self.adModel = updatedAd;
                [self pp_finishCreateSuccess];
            }];
        }];
    }];
}

- (void)pp_updateExistingAdWithImages:(NSArray<UIImage *> *)images
{
    
    NSArray *originalMediaMetadata = [self.editingAd.imageItemsRaw isKindOfClass:NSArray.class] ? self.editingAd.imageItemsRaw : @[];
    if (originalMediaMetadata.count == 0 && self.editingAd.imageItems.count > 0) {
        NSMutableArray<NSDictionary *> *legacyItems = [NSMutableArray arrayWithCapacity:self.editingAd.imageItems.count];
        for (PetImageItem *item in self.editingAd.imageItems) {
            NSDictionary *dict = [item toDictionary];
            if (dict) {
                [legacyItems addObject:dict];
            }
        }
        originalMediaMetadata = legacyItems.copy;
    }
    
    
    void (^performUpdate)(void) = ^{
        [self prepareSearchMetadataForAd:self.adModel];
        [[PetAdManager sharedManager] updatePetAd:self.adModel
                                       completion:^(NSError *error)
        {
            if (error) {
                NSLog(@"❌ [UpdateAd] Firestore update failed: %@", error);
                [self pp_handleSubmitFailure:error];
                return;
            }
            [self pp_finishUpdateSuccess];
        }];
    };

    if (!self.didMutateMediaAfterPrefill) {
        self.adModel.imageItemsRaw = originalMediaMetadata;
        performUpdate();
        return;
    }
    
    
    if ([self.imageCollection hasSelectedVideos]) {
        [self pp_uploadReusableMediaForAd:self.adModel
                               completion:^(PetAd *updatedAd, NSError *error)
        {
            if (error) {
                NSLog(@"❌ [UpdateAd] Media upload failed: %@", error);
                [self pp_handleSubmitFailure:error];
                return;
            }

            self.adModel = updatedAd;
            self.didMutateMediaAfterPrefill = NO;
            performUpdate();
        }];
        return;
    }

    // User changed media and removed all images.
    if (images.count == 0) {
        self.adModel.imageItems = @[];
        performUpdate();
        return;
    }

    // Upload images first
    [self uploadUIImages:images
                   forAd:self.adModel
               completion:^(PetAd *updatedAd, NSError *error)
    {
        if (error) {
            NSLog(@"❌ [UpdateAd] Image upload failed: %@", error);
            [self pp_handleSubmitFailure:error];
            return;
        }

        self.adModel = updatedAd;
        self.didMutateMediaAfterPrefill = NO;
        performUpdate();
    }];
}

- (void)pp_uploadReusableMediaForAd:(PetAd *)ad
                         completion:(void (^)(PetAd *updatedAd, NSError * _Nullable error))completion
{
    if (!ad || ad.adID.length == 0) {
        if (completion) {
            completion(ad, [self pp_uploadErrorWithCode:406 description:@"Missing adID before media upload."]);
        }
        return;
    }

    NSString *ownerID = [self pp_submitOwnerID];
    __weak typeof(self) weakSelf = self;
    [self.imageCollection uploadSelectedMediaWithStorageFolder:@"ads"
                                                       ownerID:ownerID
                                                     contextID:ad.adID
                                                    completion:^(PPMediaUploadResult * _Nullable result, NSError * _Nullable error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        if (error || !result) {
            if (completion) {
                completion(ad, error ?: [self pp_uploadErrorWithCode:407
                                                          description:[self pp_localizedStringForKey:@"media_upload_failed_message"
                                                                                            fallback:@"Media upload failed. Please try again."]]);
            }
            return;
        }

        ad.imageItemsRaw = result.mixedMetadata ?: @[];
        if (completion) {
            completion(ad, nil);
        }
    }];
}

- (void)pp_finishCreateSuccess
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
        self.createFlowAdID = nil;
        [[NSNotificationCenter defaultCenter]
         postNotificationName:PPAdDidFinishUploadNotification
         object:nil
         userInfo:@{
            @"ad": self.adModel,
            @"isEditing": @(NO)
         }];

        if ([self.delegate respondsToSelector:@selector(addNewAd:didCreateAd:)]) {
            [self.delegate addNewAd:self didCreateAd:self.adModel];
        }

        [self clearSavedDraft];
        [self pp_finishSubmitUI];
        [self closeAfterSuccess:NO];
    });
}

- (void)pp_finishUpdateSuccess
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
        self.didMutateMediaAfterPrefill = NO;
        [[NSNotificationCenter defaultCenter]
         postNotificationName:PPAdDidFinishUploadNotification
         object:nil
         userInfo:@{
            @"ad": self.adModel,
            @"isEditing": @(YES)
         }];

        if ([self.delegate respondsToSelector:@selector(addNewAd:didUpdateAd:)]) {
            [self.delegate addNewAd:self didUpdateAd:self.adModel];
        }

        [self clearSavedDraft];
        [self pp_finishSubmitUI];
        [self closeAfterSuccess:YES];
    });
}

- (void)pp_handleSubmitFailure:(NSError *)error
{
    NSString *title = [self pp_localizedStringForKey:@"error" fallback:@"Error"];
    NSString *fallbackSubtitle =
        [self pp_localizedStringForKey:@"submit_failed"
                              fallback:@"Unable to save your ad right now. Please try again."];
    NSLog(@"❌ [AdSubmit] Failure | domain=%@ | code=%ld | message=%@",
          error.domain ?: @"",
          (long)error.code,
          error.localizedDescription ?: @"");
    NSString *subtitle = [self pp_userFacingSubmitMessageForError:error
                                                         fallback:fallbackSubtitle];
    dispatch_async(dispatch_get_main_queue(), ^{
        [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
        [self pp_finishSubmitUI];
    });
}






- (void)pp_hideUploadIndicatorOnNavBar
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.ppUploadSpinner stopAnimating];

        if (self.ppOriginalRightItem) {
            self.ppOriginalRightItem.enabled = (!self.isSubmittingAd && !self.isPrefillInProgress);
            self.navigationItem.rightBarButtonItem =
                self.ppOriginalRightItem;
        }

        self.ppOriginalRightItem = nil;
    });
}






- (void)pp_finishSubmitUI {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.isSubmittingAd = NO;
        self.formDisabled = NO;
        [self pp_refreshFormHeroContent];
        self.scrollView.userInteractionEnabled = YES;
        self.imageCollection.userInteractionEnabled = !self.isPrefillInProgress;
        [self pp_setCircularUploadProgressVisible:NO];

        if (self.isPrefillInProgress) {
            [self pp_setMediaLoadingVisible:YES textKey:@"loading_images" fallback:@"Loading images..."];
        } else {
            [self pp_setMediaLoadingVisible:NO textKey:@"uploading_images" fallback:@"Uploading images..."];
        }

        [self pp_updateStudioReadinessRadarAnimated:YES];

        [self pp_hideUploadIndicatorOnNavBar];
    });
}

- (void)closeAfterSuccess:(BOOL)isEditing {
    // Success alert
    NSString *title = isEditing
        ? [self pp_localizedStringForKey:@"adUpdatedTitle" fallback:@"Ad updated"]
        : [self pp_localizedStringForKey:@"adDoneTitle" fallback:@"Ad posted"];
    NSString *msg = isEditing
        ? [self pp_localizedStringForKey:@"adUpdatedDesc" fallback:@"Your ad was updated successfully."]
        : [self pp_localizedStringForKey:@"adDoneDesc" fallback:@"Your ad was posted successfully."];
    
    __weak typeof(self) weakSelf = self;
    [PPAlertHelper showSuccessIn:self title:title subtitle:msg confirmAction:^(NSString * _Nullable text, BOOL didConfirm) {
        if(!didConfirm) return;
        [weakSelf pp_dismissForm];
    } cancelAction:^{
        
    }];
   
    
}

#pragma mark - Close / nav

- (void)closeForm:(UIBarButtonItem *)sender {
    (void)sender;
    [self pp_handleBackNavigation];
}

- (void)onBack
{
    [self pp_handleBackNavigation];
}

- (void)onBack:(id)sender
{
    (void)sender;
    [self pp_handleBackNavigation];
}




#pragma mark - Progress bar host



-(void)dismiss
{
    [self popoverPresentationController];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    [self pp_setPremiumTabDockHidden:YES animated:animated];
    self.view.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.scrollView.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    [self pp_refreshMediaLocalizedText];
    
    if(!self.presented)
    {
         self.presented=YES;
    }

    [self pp_refreshStudioMediaThumbnails];
    [self pp_syncGenderButtonsState];
    [self pp_updateStudioReadinessRadarAnimated:NO];
}

- (void)pp_setPremiumTabDockHidden:(BOOL)hidden animated:(BOOL)animated
{
    if ([self.tabBarController respondsToSelector:@selector(setPremiumTabDockViewHidden:animation:)]) {
        [(id)self.tabBarController setPremiumTabDockViewHidden:hidden animation:animated];
    }
}

- (UIView *)pp_modernBlurTitleViewWithTitle:(NSString *)title subtitle:(NSString *)subtitle {
    NSString *safeTitle = title ?: @"";
    NSString *safeSubtitle = subtitle ?: @"";
    UIFont *titleFont = [GM boldFontWithSize:16];
    UIFont *subtitleFont = [GM MidFontWithSize:12];
    CGFloat maxWidth = MIN(UIScreen.mainScreen.bounds.size.width * 0.62, 240.0);

    CGFloat titleWidth =
    ceil([safeTitle boundingRectWithSize:CGSizeMake(maxWidth, CGFLOAT_MAX)
                                 options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                              attributes:@{NSFontAttributeName: titleFont}
                                 context:nil].size.width);

    CGFloat subtitleWidth = 0.0;
    if (safeSubtitle.length) {
        subtitleWidth =
        ceil([safeSubtitle boundingRectWithSize:CGSizeMake(maxWidth, CGFLOAT_MAX)
                                        options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                     attributes:@{NSFontAttributeName: subtitleFont}
                                        context:nil].size.width);
    }

    CGFloat width = MIN(MAX(MAX(titleWidth, subtitleWidth) + 36.0, 156.0), maxWidth);
    CGFloat height = safeSubtitle.length ? 50.0 : 42.0;

    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, height)];
    container.backgroundColor = AppClearClr;
    container.userInteractionEnabled = NO;
    container.semanticContentAttribute =
    Language.isRTL ? UISemanticContentAttributeForceRightToLeft
                   : UISemanticContentAttributeForceLeftToRight;

    CGFloat cornerRadius = height / 2.0;
    container.layer.cornerRadius = cornerRadius;
    container.layer.borderWidth = 0.0;
    [container pp_setBorderColor:[[UIColor clearColor] colorWithAlphaComponent:0.0]];
    [container pp_setShadowColor:[UIColor colorWithWhite:0.0 alpha:0.0]];
    container.layer.shadowOffset = CGSizeMake(0, 0);
    container.layer.shadowOpacity = 0.00;
    container.layer.shadowRadius = 0.0;

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = safeSubtitle.length ? 1.0 : 0.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.userInteractionEnabled = NO;
    [container addSubview:stack];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.font = titleFont;
    titleLabel.textColor = AppPrimaryTextClr;
    titleLabel.textAlignment = NSTextAlignmentCenter;
    titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    titleLabel.numberOfLines = 1;
    titleLabel.text = safeTitle;
    [stack addArrangedSubview:titleLabel];

    if (safeSubtitle.length) {
        UILabel *subtitleLabel = [[UILabel alloc] init];
        subtitleLabel.font = subtitleFont;
        subtitleLabel.textColor = [AppPrimaryTextClr colorWithAlphaComponent:0.72];
        subtitleLabel.textAlignment = NSTextAlignmentCenter;
        subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        subtitleLabel.numberOfLines = 1;
        subtitleLabel.text = safeSubtitle;
        [stack addArrangedSubview:subtitleLabel];
    }

    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:container.leadingAnchor constant:22.0],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:container.trailingAnchor constant:-22.0],
        [stack.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:container.centerYAnchor]
    ]];

    return container;
}



- (UIView *)pp_navigationTitleViewWithTitle:(NSString *)title
                                   subtitle:(NSString * _Nullable)subtitle
                                   textColor:(UIColor * _Nullable)textColor
                                       image:(UIImage * _Nullable)image
                              showBackground:(BOOL)showBackground
{
    UIButtonConfiguration *cfg = nil;

    if (@available(iOS 26.0, *)) {
        // 🧊 Native iOS 26 glass button
        cfg = showBackground
            ? [UIButtonConfiguration glassButtonConfiguration]
            : [UIButtonConfiguration plainButtonConfiguration];

        cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        cfg.buttonSize  = UIButtonConfigurationSizeMedium;

        cfg.baseForegroundColor = textColor ?: AppPrimaryTextClr;

        // Title
        cfg.title = title ?: @"";
        cfg.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;

        cfg.titleTextAttributesTransformer =
        ^NSDictionary<NSAttributedStringKey,id> *(NSDictionary<NSAttributedStringKey,id> *incoming) {
            NSMutableDictionary *attrs = incoming.mutableCopy;
            attrs[NSFontAttributeName] = [GM boldFontWithSize:16];
            attrs[NSForegroundColorAttributeName] = textColor ?: AppPrimaryTextClr;
            return attrs;
        };

        // Subtitle (iOS 16+ supported)
        if (subtitle.length > 0) {
            cfg.subtitle = subtitle;
            cfg.subtitleTextAttributesTransformer =
            ^NSDictionary<NSAttributedStringKey,id> *(NSDictionary<NSAttributedStringKey,id> *incoming) {
                NSMutableDictionary *attrs = incoming.mutableCopy;
                attrs[NSFontAttributeName] = [GM MidFontWithSize:13];
                attrs[NSForegroundColorAttributeName] =
                [textColor ?: AppPrimaryTextClr colorWithAlphaComponent:0.75];
                return attrs;
            };
            cfg.titlePadding = 2;
        }

        // Leading icon
        if (image) {
            cfg.image = image;
            cfg.imagePlacement = NSDirectionalRectEdgeLeading;
            cfg.imagePadding = 6;
        }

        if (!showBackground) {
            cfg.background.backgroundColor =
                [UIColor.labelColor colorWithAlphaComponent:0.20];
        }
    }
    else {
        // 🧱 iOS ≤25 fallback (modern pill, blur)
        cfg = [UIButtonConfiguration filledButtonConfiguration];
        cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        cfg.baseForegroundColor = textColor ?: AppPrimaryTextClr;
        cfg.title = title ?: @"";
        cfg.image = image;
    }

    UIButton *button =
        [UIButton buttonWithConfiguration:cfg primaryAction:nil];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.clipsToBounds = YES;
    button.userInteractionEnabled = NO; // titleView behavior

    // Navigation title sizing (important!)
    [NSLayoutConstraint activateConstraints:@[
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:36]
    ]];

    return button;
}

-(void)ios26Bar
{
    NSString *buttonTitle = (self.mode == AdEditorModeEdit)
        ? [self pp_localizedStringForKey:@"saveChanges" fallback:@"Save changes"]
        : [self pp_localizedStringForKey:@"postAd" fallback:@"Publish ad"];

    UIButton *savBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [savBtn setTitle:buttonTitle forState:UIControlStateNormal];
    [PPAuthScaffoldView applyNavigationButtonStyleToButton:savBtn];
    [savBtn addTarget:self action:@selector(saveFormData:) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.rightBarButtonItem = [PPAuthScaffoldView standaloneNavigationItemWithButton:savBtn];

    UIButton *backButton = [self pp_ButtonWithSystemName:PPChevronName action:@selector(onBack:)];
    self.navigationItem.leftBarButtonItem = [PPAuthScaffoldView standaloneNavigationItemWithButton:backButton];
    [self pp_setSubmitEnabled:!self.isSubmittingAd && !self.isPrefillInProgress];
}

// generateRawWithType and formRowDescriptorValueHasChanged removed — no longer needed













 
#pragma mark - UI Reload

- (void)pp_reloadMediaUI {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self pp_reloadMediaUI];
        });
        return;
    }

    [self pp_refreshStudioMediaThumbnails];
    [self pp_updateStudioReadinessRadarAnimated:YES];
    [self pp_refreshFormHeroContent];
}


@end
