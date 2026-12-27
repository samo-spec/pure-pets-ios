//
//  PPPetRemindersViewController.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 4/7/26.
//  Modern UI refactor — card cells with type icons, skeleton, empty state, toggle, swipe delete.
//

#import "PPPetRemindersViewController.h"
#import "PPAuthScaffoldView.h"
#import "PPReminderEditorViewController.h"
#import "PPPetProfilesViewController.h"
#import "PPPetReminder.h"
#import "PPPetProfile.h"
#import "UserManager.h"
#import "Language.h"
#import "GM.h"
#import "PPReminderNotificationManager.h"
#import "PPImageLoaderManager.h"
#import "PPModernAvatarRenderer.h"
#import <Pure_Pets-Swift.h>
#import <FirebaseAuth/FirebaseAuth.h>

// ─── Helpers ──────────────────────────────────────────────

/// Returns a localized display string for a repeat-rule value.
static NSString * PPRemRepeatDisplayText(NSString *rule) {
    if ([rule isEqualToString:@"daily"])   return kLang(@"pet_reminder_repeat_daily")   ?: @"Every Day";
    if ([rule isEqualToString:@"weekly"])  return kLang(@"pet_reminder_repeat_weekly")  ?: @"Every Week";
    if ([rule isEqualToString:@"monthly"]) return kLang(@"pet_reminder_repeat_monthly") ?: @"Every Month";
    if ([rule isEqualToString:@"yearly"])  return kLang(@"pet_reminder_repeat_yearly")  ?: @"Every Year";
    return nil; // no repeat — return nil so caller can hide badge
}

static UIFont * PPRemScaledFont(UIFont *font, UIFontTextStyle textStyle) {
    UIFont *baseFont = font ?: [UIFont preferredFontForTextStyle:textStyle];
    return [[UIFontMetrics metricsForTextStyle:textStyle] scaledFontForFont:baseFont];
}

static NSString *PPRemAgendaDate(NSDate *date, BOOL timeOnly) {
    if (!date) return kLang(@"pet_reminder_no_date");
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:Language.isRTL ? @"ar" : @"en"];
    formatter.dateStyle = timeOnly ? NSDateFormatterNoStyle : NSDateFormatterFullStyle;
    formatter.timeStyle = timeOnly ? NSDateFormatterShortStyle : NSDateFormatterNoStyle;
    return [formatter stringFromDate:date];
}

static NSString *PPRemInboxDay(NSDate *date) {
    if (!date) return kLang(@"pet_reminder_no_date");
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:Language.isRTL ? @"ar" : @"en"];
    formatter.dateStyle = NSDateFormatterMediumStyle;
    formatter.doesRelativeDateFormatting = YES;
    return [formatter stringFromDate:date];
}

static BOOL PPRemUsesAccessibilityLayout(UITraitCollection *traits) {
    return UIContentSizeCategoryIsAccessibilityCategory(traits.preferredContentSizeCategory);
}

static UIColor * PPRemTypeColor(PPPetReminderType type) {
    switch (type) {
        case PPPetReminderTypeFood: return AppWarningClr;
        case PPPetReminderTypeAppointment: return AppPrimaryClr;
        case PPPetReminderTypeVaccination:
        default: return AppInfoClr;
    }
}

static NSString * PPRemTypeSymbolName(PPPetReminderType type) {
    switch (type) {
        case PPPetReminderTypeFood: return @"fork.knife";
        case PPPetReminderTypeAppointment: return @"calendar.badge.clock";
        case PPPetReminderTypeVaccination:
        default: return @"syringe.fill";
    }
}

static NSLayoutConstraint * PPRemPreferredCardWidth(UIView *card, UIView *container, CGFloat margin) {
    NSLayoutConstraint *constraint = [card.widthAnchor constraintEqualToAnchor:container.widthAnchor
                                                                      constant:-(margin * 2.0)];
    constraint.priority = 999;
    return constraint;
}

// ─── Skeleton Cell ────────────────────────────────────────

@interface PPReminderSkeletonCell : UITableViewCell
@property (nonatomic, strong) UIView *cardContainer;
- (void)configureAsAccessibilityStatus:(BOOL)isStatus;
@end

@implementation PPReminderSkeletonCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    self = [super initWithStyle:style reuseIdentifier:rid];
    if (!self) return nil;
    self.selectionStyle  = UITableViewCellSelectionStyleNone;
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.accessibilityElementsHidden = YES;

    UIView *card = [UIView new];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    PPPetsApplySurfaceStyle(card, PPCornerCard);
    [self.contentView addSubview:card];
    self.cardContainer = card;

    UIView *icon = [self pp_sh:44 h:44 r:PPCorner16];
    UIView *l1   = [self pp_sh:152 h:15 r:7.5];
    UIView *l2   = [self pp_sh:112 h:12 r:6];
    [card addSubview:icon]; [card addSubview:l1]; [card addSubview:l2];

    NSLayoutConstraint *preferredWidth = PPRemPreferredCardWidth(card, self.contentView, PPScreenMargin);

    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor      constraintEqualToAnchor:self.contentView.topAnchor      constant:PPSpaceXS],
        [card.bottomAnchor   constraintEqualToAnchor:self.contentView.bottomAnchor   constant:-PPSpaceXS],
        [card.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
        [card.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.leadingAnchor constant:PPScreenMargin],
        [card.trailingAnchor constraintLessThanOrEqualToAnchor:self.contentView.trailingAnchor constant:-PPScreenMargin],
        [card.widthAnchor constraintLessThanOrEqualToConstant:680.0],
        preferredWidth,
        [card.heightAnchor constraintGreaterThanOrEqualToConstant:84.0],

        [icon.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:PPSpaceBase],
        [icon.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        [icon.widthAnchor   constraintEqualToConstant:44],
        [icon.heightAnchor  constraintEqualToConstant:44],

        [l1.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:PPSpaceMD],
        [l1.topAnchor     constraintEqualToAnchor:icon.topAnchor constant:PPSpaceXXS],
        [l1.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-PPSpaceBase],
        [l2.leadingAnchor constraintEqualToAnchor:l1.leadingAnchor],
        [l2.topAnchor     constraintEqualToAnchor:l1.bottomAnchor constant:PPSpaceSM],
        [l2.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-PPSpaceBase],
    ]];
    return self;
}

- (void)configureAsAccessibilityStatus:(BOOL)isStatus {
    self.accessibilityElementsHidden = !isStatus;
    self.isAccessibilityElement = isStatus;
    self.accessibilityLabel = isStatus ? (kLang(@"please_wait") ?: @"Loading") : nil;
    self.accessibilityTraits = isStatus ? UIAccessibilityTraitUpdatesFrequently : UIAccessibilityTraitNone;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
        PPPetsApplySurfaceStyle(self.cardContainer, PPCornerCard);
        self.cardContainer.layer.shadowOpacity = 0;
    }
}

- (UIView *)pp_sh:(CGFloat)w h:(CGFloat)h r:(CGFloat)r {
    UIView *v = [UIView new];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    v.backgroundColor = UIColor.tertiarySystemFillColor;
    PPApplyContinuousCorners(v, r);
    [v.widthAnchor  constraintEqualToConstant:w].active = YES;
    [v.heightAnchor constraintEqualToConstant:h].active = YES;
    return v;
}

@end

// ─── Reminder Card Cell ───────────────────────────────────

@interface PPReminderCardCell : UITableViewCell
@property (nonatomic, strong) UIView      *cardContainer;
@property (nonatomic, strong) UIView      *typeMarker;
@property (nonatomic, strong) UIView      *iconWell;
@property (nonatomic, strong) UIImageView *typeIcon;
@property (nonatomic, strong) UILabel     *titleLabel;
@property (nonatomic, strong) UILabel     *detailLabel;
@property (nonatomic, strong) UILabel     *dateLabel;
@property (nonatomic, strong) UIView      *repeatBadge;
@property (nonatomic, strong) UILabel     *repeatLabel;
@property (nonatomic, strong) UIStackView *metaStack;
@property (nonatomic, strong) UISwitch    *enableSwitch;
@property (nonatomic, strong) NSLayoutConstraint *titleToSwitchConstraint;
@property (nonatomic, strong) NSLayoutConstraint *titleToCardConstraint;
@property (nonatomic, strong) NSLayoutConstraint *detailToSwitchConstraint;
@property (nonatomic, strong) NSLayoutConstraint *detailToCardConstraint;
@property (nonatomic, strong) NSLayoutConstraint *switchCenterConstraint;
@property (nonatomic, strong) NSLayoutConstraint *metaBottomConstraint;
@property (nonatomic, strong) NSLayoutConstraint *switchTopAccessibilityConstraint;
@property (nonatomic, strong) NSLayoutConstraint *switchBottomAccessibilityConstraint;
@property (nonatomic, copy)   void (^onToggle)(BOOL on);
@property (nonatomic, copy)   void (^onOpen)(void);
@end

@implementation PPReminderCardCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    self = [super initWithStyle:style reuseIdentifier:rid];
    if (!self) return nil;
    self.selectionStyle  = UITableViewCellSelectionStyleNone;
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;

    _cardContainer = [UIView new];
    _cardContainer.translatesAutoresizingMaskIntoConstraints = NO;
    PPPetsApplySurfaceStyle(_cardContainer, PPCornerCard);
    _cardContainer.layer.shadowOpacity = 0;
    [self.contentView addSubview:_cardContainer];

    _typeMarker = [UIView new];
    _typeMarker.translatesAutoresizingMaskIntoConstraints = NO;
    PPApplyContinuousCorners(_typeMarker, 1.5);
    [_cardContainer addSubview:_typeMarker];

    _iconWell = [UIView new];
    _iconWell.translatesAutoresizingMaskIntoConstraints = NO;
    PPApplyContinuousCorners(_iconWell, PPCorner16);
    [_cardContainer addSubview:_iconWell];

    _typeIcon = [UIImageView new];
    _typeIcon.translatesAutoresizingMaskIntoConstraints = NO;
    _typeIcon.contentMode = UIViewContentModeScaleAspectFit;
    [_iconWell addSubview:_typeIcon];

    _titleLabel = [UILabel new];
    _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _titleLabel.font          = PPRemScaledFont([GM boldFontWithSize:PPFontHeadline], UIFontTextStyleHeadline);
    _titleLabel.textColor     = AppPrimaryTextClr;
    _titleLabel.numberOfLines = 0;
    _titleLabel.adjustsFontForContentSizeCategory = YES;
    [_cardContainer addSubview:_titleLabel];

    _detailLabel = [UILabel new];
    _detailLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _detailLabel.font      = PPRemScaledFont([GM MidFontWithSize:PPFontSubheadline], UIFontTextStyleSubheadline);
    _detailLabel.textColor = PPPetsUISecondaryTextColor();
    _detailLabel.numberOfLines = 0;
    _detailLabel.adjustsFontForContentSizeCategory = YES;
    [_cardContainer addSubview:_detailLabel];

    _dateLabel = [UILabel new];
    _dateLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _dateLabel.font      = PPRemScaledFont([GM MidFontWithSize:PPFontFootnote], UIFontTextStyleFootnote);
    _dateLabel.textColor = AppPrimaryTextClr;
    _dateLabel.numberOfLines = 0;
    _dateLabel.adjustsFontForContentSizeCategory = YES;

    _repeatBadge = [UIView new];
    _repeatBadge.translatesAutoresizingMaskIntoConstraints = NO;
    _repeatBadge.backgroundColor = [PPPetsUIBrandColor() colorWithAlphaComponent:0.10];
    PPApplyContinuousCorners(_repeatBadge, PPCornerSmall);
    _repeatBadge.layer.masksToBounds = YES;

    _repeatLabel = [UILabel new];
    _repeatLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _repeatLabel.font = PPRemScaledFont([GM MidFontWithSize:PPFontCaption1], UIFontTextStyleCaption1);
    _repeatLabel.textColor = PPPetsUIBrandColor();
    _repeatLabel.adjustsFontForContentSizeCategory = YES;
    _repeatLabel.numberOfLines = 0;
    [_repeatBadge addSubview:_repeatLabel];

    _metaStack = [[UIStackView alloc] initWithArrangedSubviews:@[_dateLabel, _repeatBadge]];
    _metaStack.translatesAutoresizingMaskIntoConstraints = NO;
    _metaStack.axis = UILayoutConstraintAxisHorizontal;
    _metaStack.alignment = UIStackViewAlignmentCenter;
    _metaStack.spacing = PPSpaceSM;
    [_cardContainer addSubview:_metaStack];

    _enableSwitch = [UISwitch new];
    _enableSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    _enableSwitch.onTintColor = PPPetsUIBrandColor();
    _enableSwitch.isAccessibilityElement = NO;
    [_enableSwitch addTarget:self action:@selector(pp_toggled) forControlEvents:UIControlEventValueChanged];
    [_cardContainer addSubview:_enableSwitch];

    NSLayoutConstraint *preferredWidth = PPRemPreferredCardWidth(_cardContainer, self.contentView, PPScreenMargin);
    self.titleToSwitchConstraint = [_titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_enableSwitch.leadingAnchor constant:-PPSpaceMD];
    self.titleToCardConstraint = [_titleLabel.trailingAnchor constraintEqualToAnchor:_cardContainer.trailingAnchor constant:-PPSpaceBase];
    self.detailToSwitchConstraint = [_detailLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_enableSwitch.leadingAnchor constant:-PPSpaceMD];
    self.detailToCardConstraint = [_detailLabel.trailingAnchor constraintEqualToAnchor:_cardContainer.trailingAnchor constant:-PPSpaceBase];
    self.switchCenterConstraint = [_enableSwitch.centerYAnchor constraintEqualToAnchor:_iconWell.centerYAnchor];
    self.metaBottomConstraint = [_metaStack.bottomAnchor constraintEqualToAnchor:_cardContainer.bottomAnchor constant:-PPSpaceBase];
    self.switchTopAccessibilityConstraint = [_enableSwitch.topAnchor constraintEqualToAnchor:_metaStack.bottomAnchor constant:PPSpaceMD];
    self.switchBottomAccessibilityConstraint = [_enableSwitch.bottomAnchor constraintEqualToAnchor:_cardContainer.bottomAnchor constant:-PPSpaceBase];

    [NSLayoutConstraint activateConstraints:@[
        [_cardContainer.topAnchor      constraintEqualToAnchor:self.contentView.topAnchor      constant:PPSpaceXS],
        [_cardContainer.bottomAnchor   constraintEqualToAnchor:self.contentView.bottomAnchor   constant:-PPSpaceXS],
        [_cardContainer.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
        [_cardContainer.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.leadingAnchor constant:PPScreenMargin],
        [_cardContainer.trailingAnchor constraintLessThanOrEqualToAnchor:self.contentView.trailingAnchor constant:-PPScreenMargin],
        [_cardContainer.widthAnchor constraintLessThanOrEqualToConstant:680.0],
        preferredWidth,

        [_typeMarker.leadingAnchor constraintEqualToAnchor:_cardContainer.leadingAnchor],
        [_typeMarker.topAnchor constraintEqualToAnchor:_cardContainer.topAnchor constant:PPSpaceBase],
        [_typeMarker.bottomAnchor constraintEqualToAnchor:_cardContainer.bottomAnchor constant:-PPSpaceBase],
        [_typeMarker.widthAnchor constraintEqualToConstant:3.0],

        [_iconWell.leadingAnchor constraintEqualToAnchor:_cardContainer.leadingAnchor constant:PPSpaceBase],
        [_iconWell.topAnchor constraintEqualToAnchor:_cardContainer.topAnchor constant:PPSpaceBase],
        [_iconWell.widthAnchor constraintEqualToConstant:44.0],
        [_iconWell.heightAnchor constraintEqualToConstant:44.0],
        [_iconWell.bottomAnchor constraintLessThanOrEqualToAnchor:_cardContainer.bottomAnchor constant:-PPSpaceBase],

        [_typeIcon.centerXAnchor constraintEqualToAnchor:_iconWell.centerXAnchor],
        [_typeIcon.centerYAnchor constraintEqualToAnchor:_iconWell.centerYAnchor],
        [_typeIcon.widthAnchor   constraintEqualToConstant:20],
        [_typeIcon.heightAnchor  constraintEqualToConstant:20],

        [_enableSwitch.trailingAnchor constraintEqualToAnchor:_cardContainer.trailingAnchor constant:-PPSpaceBase],

        [_titleLabel.topAnchor      constraintEqualToAnchor:_cardContainer.topAnchor constant:PPSpaceBase],
        [_titleLabel.leadingAnchor  constraintEqualToAnchor:_iconWell.trailingAnchor constant:PPSpaceMD],

        [_detailLabel.topAnchor     constraintEqualToAnchor:_titleLabel.bottomAnchor constant:PPSpaceXXS],
        [_detailLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],

        [_metaStack.topAnchor constraintEqualToAnchor:_detailLabel.bottomAnchor constant:PPSpaceSM],
        [_metaStack.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
        [_metaStack.trailingAnchor constraintLessThanOrEqualToAnchor:_cardContainer.trailingAnchor constant:-PPSpaceBase],

        [_repeatLabel.topAnchor constraintEqualToAnchor:_repeatBadge.topAnchor constant:PPSpaceXS],
        [_repeatLabel.leadingAnchor constraintEqualToAnchor:_repeatBadge.leadingAnchor constant:PPSpaceSM],
        [_repeatLabel.trailingAnchor constraintEqualToAnchor:_repeatBadge.trailingAnchor constant:-PPSpaceSM],
        [_repeatLabel.bottomAnchor constraintEqualToAnchor:_repeatBadge.bottomAnchor constant:-PPSpaceXS],

        self.titleToSwitchConstraint,
        self.detailToSwitchConstraint,
        self.switchCenterConstraint,
        self.metaBottomConstraint,
    ]];

    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self pp_updateAdaptiveLayout];
    return self;
}

- (void)configureWithReminder:(PPPetReminder *)rem petName:(NSString *)petName {
    self.titleLabel.text = rem.title.length ? rem.title : [rem displayTypeText];

    NSString *pName   = petName.length ? petName : (kLang(@"pet_unknown") ?: @"Pet");
    NSString *typeTxt = [rem displayTypeText];
    self.detailLabel.text = [NSString stringWithFormat:@"%@ · %@", pName, typeTxt];

    self.dateLabel.text = PPRemAgendaDate(rem.fireDate, YES);
    self.enableSwitch.on = rem.enabled;

    NSString *repeatText = PPRemRepeatDisplayText(rem.repeatRule);
    if (repeatText.length > 0) {
        self.repeatBadge.hidden = NO;
        self.repeatLabel.text = repeatText;
    } else {
        self.repeatBadge.hidden = YES;
    }

    UIColor *typeColor = PPRemTypeColor(rem.type);
    self.typeMarker.backgroundColor = typeColor;
    self.iconWell.backgroundColor = [typeColor colorWithAlphaComponent:0.12];
    self.typeIcon.tintColor = typeColor;
    self.typeIcon.image = [[UIImage systemImageNamed:PPRemTypeSymbolName(rem.type)] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    self.cardContainer.alpha = 1.0; // Disabled status is communicated by switch and VoiceOver, not reduced legibility.

    self.cardContainer.semanticContentAttribute = PPPetsCurrentSemanticAttribute();
    self.titleLabel.textAlignment  = Language.alignmentForCurrentLanguage;
    self.detailLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.dateLabel.textAlignment   = Language.alignmentForCurrentLanguage;
    self.repeatLabel.textAlignment = Language.alignmentForCurrentLanguage;

    NSMutableArray<NSString *> *accessibilityParts = [NSMutableArray arrayWithArray:@[
        self.titleLabel.text ?: @"",
        self.detailLabel.text ?: @"",
        PPRemAgendaDate(rem.fireDate, NO) ?: @"",
        self.dateLabel.text ?: @""
    ]];
    if (repeatText.length) [accessibilityParts addObject:repeatText];
    self.accessibilityLabel = [accessibilityParts componentsJoinedByString:@", "];
    self.accessibilityValue = rem.enabled
        ? (kLang(@"pet_reminder_enabled") ?: @"Enabled")
        : (kLang(@"statusDisabled") ?: @"Disabled");
    [self pp_updateAccessibilityToggleAction];
}

- (void)pp_toggled {
    self.accessibilityValue = self.enableSwitch.isOn
        ? (kLang(@"pet_reminder_enabled") ?: @"Enabled")
        : (kLang(@"statusDisabled") ?: @"Disabled");
    [self pp_updateAccessibilityToggleAction];
    if (self.onToggle) self.onToggle(self.enableSwitch.isOn);
}

- (void)pp_updateAccessibilityToggleAction {
    NSString *toggleTitle = self.enableSwitch.isOn
        ? (kLang(@"pet_reminder_disable") ?: @"Disable")
        : (kLang(@"pet_reminder_enable") ?: @"Enable");
    self.accessibilityCustomActions = @[
        [[UIAccessibilityCustomAction alloc] initWithName:toggleTitle
                                                  target:self
                                                selector:@selector(pp_accessibilityToggle:)]
    ];
}

- (BOOL)pp_accessibilityToggle:(__unused UIAccessibilityCustomAction *)action {
    [self.enableSwitch setOn:!self.enableSwitch.isOn animated:NO];
    [self pp_toggled];
    return YES;
}

- (BOOL)accessibilityActivate {
    if (self.onOpen) self.onOpen();
    return self.onOpen != nil;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.onToggle = nil;
    self.onOpen = nil;
    self.accessibilityCustomActions = nil;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (![self.traitCollection.preferredContentSizeCategory isEqualToString:previousTraitCollection.preferredContentSizeCategory]) {
        [self pp_updateAdaptiveLayout];
    }
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
        PPPetsApplySurfaceStyle(self.cardContainer, PPCornerCard);
        self.cardContainer.layer.shadowOpacity = 0;
    }
}

- (void)pp_updateAdaptiveLayout {
    BOOL accessibilityLayout = PPRemUsesAccessibilityLayout(self.traitCollection);
    self.metaStack.axis = accessibilityLayout ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    self.metaStack.alignment = accessibilityLayout ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
    self.titleToSwitchConstraint.active = !accessibilityLayout;
    self.switchCenterConstraint.active = !accessibilityLayout;
    self.metaBottomConstraint.active = !accessibilityLayout;
    self.titleToCardConstraint.active = accessibilityLayout;
    self.detailToSwitchConstraint.active = !accessibilityLayout;
    self.detailToCardConstraint.active = accessibilityLayout;
    self.switchTopAccessibilityConstraint.active = accessibilityLayout;
    self.switchBottomAccessibilityConstraint.active = accessibilityLayout;
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    highlighted ? PPTapFeedbackDown(self.cardContainer) : PPTapFeedbackUp(self.cardContainer);
}

@end

// ─── Care Summary ──────────────────────────────────────────

@interface PPReminderMetricView : UIView
@property (nonatomic, strong) UIColor *accentColor;
@property (nonatomic, strong) UIView *iconWell;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *valueLabel;
@property (nonatomic, strong) UILabel *captionLabel;
@property (nonatomic, copy) void (^onAccessibilityActivate)(void);
- (instancetype)initWithSymbolName:(NSString *)symbolName accentColor:(UIColor *)accentColor;
- (void)configureWithValue:(NSString *)value caption:(NSString *)caption;
@end

@implementation PPReminderMetricView

- (instancetype)initWithSymbolName:(NSString *)symbolName accentColor:(UIColor *)accentColor {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;

    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.accentColor = accentColor ?: AppPrimaryClr;
    self.backgroundColor = UIColor.clearColor;
    self.layer.borderWidth = 0;
    self.layer.shadowOpacity = 0;

    _iconWell = [UIView new];
    _iconWell.translatesAutoresizingMaskIntoConstraints = NO;
    _iconWell.backgroundColor = [self.accentColor colorWithAlphaComponent:0.11];
    PPApplyContinuousCorners(_iconWell, PPCornerSmall);
    [self addSubview:_iconWell];

    _iconView = [UIImageView new];
    _iconView.translatesAutoresizingMaskIntoConstraints = NO;
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    _iconView.tintColor = self.accentColor;
    _iconView.image = [UIImage systemImageNamed:symbolName];
    _iconView.isAccessibilityElement = NO;
    [_iconWell addSubview:_iconView];

    _valueLabel = [UILabel new];
    _valueLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _valueLabel.font = PPRemScaledFont([GM boldFontWithSize:PPFontTitle3], UIFontTextStyleTitle3);
    _valueLabel.textColor = AppPrimaryTextClr;
    _valueLabel.adjustsFontForContentSizeCategory = YES;
    _valueLabel.numberOfLines = 1;
    [self addSubview:_valueLabel];

    _captionLabel = [UILabel new];
    _captionLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _captionLabel.font = PPRemScaledFont([GM MidFontWithSize:PPFontFootnote], UIFontTextStyleFootnote);
    _captionLabel.textColor = AppSecondaryTextClr;
    _captionLabel.adjustsFontForContentSizeCategory = YES;
    _captionLabel.numberOfLines = 0;
    [self addSubview:_captionLabel];

    [NSLayoutConstraint activateConstraints:@[
        [self.heightAnchor constraintGreaterThanOrEqualToConstant:64.0],

        [_iconWell.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:PPSpaceSM],
        [_iconWell.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_iconWell.widthAnchor constraintEqualToConstant:32.0],
        [_iconWell.heightAnchor constraintEqualToConstant:32.0],

        [_iconView.centerXAnchor constraintEqualToAnchor:_iconWell.centerXAnchor],
        [_iconView.centerYAnchor constraintEqualToAnchor:_iconWell.centerYAnchor],
        [_iconView.widthAnchor constraintEqualToConstant:19.0],
        [_iconView.heightAnchor constraintEqualToConstant:19.0],

        [_valueLabel.topAnchor constraintEqualToAnchor:self.topAnchor constant:PPSpaceSM],
        [_valueLabel.leadingAnchor constraintEqualToAnchor:_iconWell.trailingAnchor constant:PPSpaceSM],
        [_valueLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-PPSpaceSM],

        [_captionLabel.topAnchor constraintEqualToAnchor:_valueLabel.bottomAnchor constant:PPSpaceXXS],
        [_captionLabel.leadingAnchor constraintEqualToAnchor:_valueLabel.leadingAnchor],
        [_captionLabel.trailingAnchor constraintEqualToAnchor:_valueLabel.trailingAnchor],
        [_captionLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-PPSpaceSM],
    ]];

    self.isAccessibilityElement = YES;
    _valueLabel.isAccessibilityElement = NO;
    _captionLabel.isAccessibilityElement = NO;
    return self;
}

- (void)configureWithValue:(NSString *)value caption:(NSString *)caption {
    self.valueLabel.text = value ?: @"0";
    self.captionLabel.text = caption ?: @"";
    self.valueLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.captionLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.semanticContentAttribute = PPPetsCurrentSemanticAttribute();
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", self.valueLabel.text, self.captionLabel.text];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
        self.backgroundColor = UIColor.clearColor;
    self.layer.borderWidth = 0;
    self.layer.shadowOpacity = 0;
        self.iconWell.backgroundColor = [self.accentColor colorWithAlphaComponent:0.11];
    }
}

- (BOOL)accessibilityActivate {
    if (!self.onAccessibilityActivate) return NO;
    self.onAccessibilityActivate();
    return YES;
}

@end

#pragma mark - Inbox reminder tags

static void PPRemLoadPortrait(UIImageView *view, PPPetProfile *pet, NSString *fallbackSymbol) {
    [[PPImageLoaderManager shared] cancelImageLoadForImageView:view];
    UIImage *placeholder = pet.name.length
        ? [PPModernAvatarRenderer avatarImageForName:pet.name size:96]
        : [UIImage systemImageNamed:fallbackSymbol];
    view.image = placeholder;
    view.contentMode = pet.name.length || pet.imageURL.length ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    if (pet.imageURL.length) {
        [[PPImageLoaderManager shared] setImageOnImageView:view url:pet.imageURL placeholder:placeholder complation:nil];
    }
}

@interface PPReminderPetButton : UIButton
@property (nonatomic, strong) UILabel *caption;
@property (nonatomic, strong) UIImageView *portrait;
@end

@implementation PPReminderPetButton
- (void)setSelected:(BOOL)selected {
    [super setSelected:selected];
    self.backgroundColor = selected ? PPInboxPalette.ink : PPInboxPalette.card;
    self.caption.textColor = selected ? PPInboxPalette.card : PPInboxPalette.ink;
    self.portrait.tintColor = self.caption.textColor;
    self.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
    self.layer.borderWidth = selected ? 0 : 0.75;
    self.layer.borderColor = [PPInboxPalette.thread colorWithAlphaComponent:0.24].CGColor;
}
@end

@interface PPReminderTagFold : UIView
@end

@implementation PPReminderTagFold
- (void)drawRect:(CGRect)rect {
    CGFloat y = CGRectGetMidY(self.bounds), width = CGRectGetWidth(self.bounds);
    [PPInboxPalette.canvas setFill];
    for (NSNumber *x in @[@0, @(width)]) {
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x.doubleValue - 9, y - 9, 18, 18)] fill];
    }
    UIBezierPath *seam = [UIBezierPath bezierPath];
    CGFloat dash[] = { 3, 5 };
    [seam setLineDash:dash count:2 phase:0];
    [seam moveToPoint:CGPointMake(18, y)];
    [seam addLineToPoint:CGPointMake(width - 18, y)];
    [[PPInboxPalette.thread colorWithAlphaComponent:0.48] setStroke];
    [seam stroke];
}
@end

static UILabel *PPRemTagLabel(UIFont *font, UIFontTextStyle style, UIColor *color) {
    UILabel *label = [UILabel new];
    label.font = PPRemScaledFont(font, style);
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = 0;
    label.textColor = color;
    label.textAlignment = Language.alignmentForCurrentLanguage;
    return label;
}

@interface PPReminderTagCell : UITableViewCell
@property (nonatomic, strong) UIImageView *portrait;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *detail;
@property (nonatomic, strong) UILabel *time;
@property (nonatomic, strong) UISwitch *toggle;
@property (nonatomic, strong) UIStackView *identity;
@property (nonatomic, strong) UIStackView *controls;
@property (nonatomic, strong) UIButton *editButton;
@property (nonatomic, strong) UIButton *undoButton;
@property (nonatomic, copy) void (^onToggle)(BOOL enabled);
@property (nonatomic, copy) void (^onOpen)(void);
@property (nonatomic, copy) void (^onUndo)(void);
@end

static NSString *const kRemInboxEmptyID = @"PPInboxEmptyReminders";
static NSString *const kRemLeadID = @"PPReminderLeadTag";
static NSString *const kRemTagID = @"PPReminderTag";

@implementation PPReminderTagCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    self = [super initWithStyle:style reuseIdentifier:rid];
    if (!self) return nil;
    BOOL lead = [rid isEqualToString:kRemLeadID];
    self.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.isAccessibilityElement = NO;

    UIView *card = [UIView new];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = lead ? PPInboxPalette.honey : PPInboxPalette.card;
    card.layer.cornerRadius = lead ? 26 : 22;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    [self.contentView addSubview:card];

    CGFloat side = lead ? 66 : 46, inset = lead ? 20 : 14;
    _portrait = [UIImageView new];
    _portrait.translatesAutoresizingMaskIntoConstraints = NO;
    _portrait.tintColor = PPInboxPalette.thread;
    _portrait.backgroundColor = [PPInboxPalette.thread colorWithAlphaComponent:0.12];
    _portrait.clipsToBounds = YES;
    _portrait.layer.cornerRadius = lead ? 22 : 16;
    _portrait.layer.cornerCurve = kCACornerCurveContinuous;
    _portrait.isAccessibilityElement = NO;
    UIView *tag = [UIView new];
    [tag addSubview:_portrait];
    UIView *ring = [UIView new];
    ring.translatesAutoresizingMaskIntoConstraints = NO;
    ring.layer.cornerRadius = 6;
    ring.backgroundColor = PPInboxPalette.thread;
    UIView *eyelet = [UIView new];
    eyelet.backgroundColor = card.backgroundColor;
    eyelet.frame = CGRectMake(3, 3, 6, 6);
    eyelet.layer.cornerRadius = 3;
    [ring addSubview:eyelet];
    if (lead) {
        UIView *cord = [UIView new];
        cord.backgroundColor = PPInboxPalette.thread;
        cord.translatesAutoresizingMaskIntoConstraints = NO;
        cord.transform = CGAffineTransformMakeRotation(Language.isRTL ? -0.14 : 0.14);
        [tag addSubview:cord];
        [NSLayoutConstraint activateConstraints:@[
            [cord.widthAnchor constraintEqualToConstant:1.6],
            [cord.heightAnchor constraintEqualToConstant:20],
            [cord.centerXAnchor constraintEqualToAnchor:tag.centerXAnchor],
            [cord.bottomAnchor constraintEqualToAnchor:tag.topAnchor]
        ]];
    }
    [tag addSubview:ring];

    _title = PPRemTagLabel([GM boldFontWithSize:lead ? 22 : 19], UIFontTextStyleHeadline, PPInboxPalette.ink);
    _time = PPRemTagLabel([GM boldFontWithSize:16], UIFontTextStyleSubheadline, PPInboxPalette.thread);
    _detail = PPRemTagLabel([GM MidFontWithSize:lead ? 19 : 16], UIFontTextStyleBody,
                            lead ? PPInboxPalette.ink : PPInboxPalette.secondary);
    UIStackView *labels = [[UIStackView alloc] initWithArrangedSubviews:lead
                            ? @[_title, _time] : @[_title, _detail, _time]];
    labels.axis = UILayoutConstraintAxisVertical;
    labels.spacing = 2;
    _identity = [[UIStackView alloc] initWithArrangedSubviews:@[tag, labels]];
    _identity.spacing = 14;

    _toggle = [UISwitch new];
    _toggle.onTintColor = UIColor.systemGreenColor;
    [_toggle setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_toggle addTarget:self action:@selector(pp_changed) forControlEvents:UIControlEventValueChanged];

    UIStackView *body = [UIStackView new];
    body.translatesAutoresizingMaskIntoConstraints = NO;
    body.axis = UILayoutConstraintAxisVertical;
    body.spacing = 10;
    [card addSubview:body];
    if (lead) {
        [body addArrangedSubview:_identity];
        [body addArrangedSubview:_detail];
        PPReminderTagFold *fold = [PPReminderTagFold new];
        fold.backgroundColor = UIColor.clearColor;
        fold.contentMode = UIViewContentModeRedraw;
        UIView *slot = [UIView new];
        [slot.heightAnchor constraintEqualToConstant:18].active = YES;
        fold.translatesAutoresizingMaskIntoConstraints = NO;
        [slot addSubview:fold];
        [body addArrangedSubview:slot];
        [NSLayoutConstraint activateConstraints:@[
            [fold.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
            [fold.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
            [fold.topAnchor constraintEqualToAnchor:slot.topAnchor],
            [fold.bottomAnchor constraintEqualToAnchor:slot.bottomAnchor]
        ]];
        UIButtonConfiguration *edit = [UIButtonConfiguration filledButtonConfiguration];
        edit.title = kLang(@"Edit");
        edit.image = [UIImage systemImageNamed:@"pencil"];
        edit.imagePadding = 7;
        edit.contentInsets = NSDirectionalEdgeInsetsMake(8, 20, 8, 20);
        edit.baseBackgroundColor = PPInboxPalette.ink;
        edit.baseForegroundColor = PPInboxPalette.card;
        edit.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        edit.titleLineBreakMode = NSLineBreakByWordWrapping;
        _editButton = [UIButton buttonWithConfiguration:edit primaryAction:nil];
        [_editButton.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [_editButton addTarget:self action:@selector(pp_edit) forControlEvents:UIControlEventTouchUpInside];
        UIView *spacer = [UIView new];
        [spacer.heightAnchor constraintEqualToConstant:0].active = YES;
        _controls = [[UIStackView alloc] initWithArrangedSubviews:@[_editButton, spacer, _toggle]];
    } else {
        _controls = [[UIStackView alloc] initWithArrangedSubviews:@[_identity, _toggle]];
    }
    _controls.spacing = 10;
    [body addArrangedSubview:_controls];
    UIButtonConfiguration *undo = [UIButtonConfiguration plainButtonConfiguration];
    undo.title = kLang(@"Undo");
    undo.image = [UIImage systemImageNamed:@"arrow.uturn.backward"];
    undo.imagePadding = 6;
    undo.baseForegroundColor = PPInboxPalette.ink;
    undo.titleLineBreakMode = NSLineBreakByWordWrapping;
    _undoButton = [UIButton buttonWithConfiguration:undo primaryAction:nil];
    [_undoButton addTarget:self action:@selector(pp_undo) forControlEvents:UIControlEventTouchUpInside];
    NSLayoutConstraint *undoHeight = [_undoButton.heightAnchor constraintGreaterThanOrEqualToConstant:44];
    undoHeight.priority = 999;
    undoHeight.active = YES;
    [body addArrangedSubview:_undoButton];

    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:5],
        [card.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-5],
        [card.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
        [card.widthAnchor constraintLessThanOrEqualToConstant:680],
        PPRemPreferredCardWidth(card, self.contentView, PPScreenMargin),
        [body.topAnchor constraintEqualToAnchor:card.topAnchor constant:inset],
        [body.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-inset],
        [body.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:inset],
        [body.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-inset],
        [tag.widthAnchor constraintEqualToConstant:side],
        [tag.heightAnchor constraintEqualToConstant:side],
        [_portrait.widthAnchor constraintEqualToAnchor:tag.widthAnchor],
        [_portrait.heightAnchor constraintEqualToAnchor:tag.heightAnchor],
        [_portrait.centerXAnchor constraintEqualToAnchor:tag.centerXAnchor],
        [_portrait.centerYAnchor constraintEqualToAnchor:tag.centerYAnchor],
        [ring.widthAnchor constraintEqualToConstant:12],
        [ring.heightAnchor constraintEqualToConstant:12],
        [ring.centerXAnchor constraintEqualToAnchor:tag.centerXAnchor],
        [ring.centerYAnchor constraintEqualToAnchor:tag.topAnchor]
    ]];
    return self;
}

- (void)configureWithReminder:(PPPetReminder *)rem pet:(PPPetProfile *)pet pending:(BOOL)pending undo:(BOOL)undo {
    self.contentView.semanticContentAttribute = PPPetsCurrentSemanticAttribute();
    BOOL large = PPRemUsesAccessibilityLayout(self.traitCollection);
    self.identity.axis = large ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    self.identity.alignment = large ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
    self.controls.axis = large ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    self.controls.alignment = large ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
    if (self.editButton) self.controls.arrangedSubviews[1].hidden = large;
    self.portrait.transform = CGAffineTransformMakeRotation(Language.isRTL ? 0.065 : -0.065);
    PPRemLoadPortrait(self.portrait, pet, PPRemTypeSymbolName(rem.type));

    NSString *type = [rem displayTypeText];
    self.title.text = rem.title.length ? rem.title : type;
    NSString *time = PPRemAgendaDate(rem.fireDate, YES);
    self.time.text = self.editButton && rem.fireDate
        ? [NSString stringWithFormat:@"%@ · %@", PPRemInboxDay(rem.fireDate), time] : time;
    NSMutableArray *parts = [NSMutableArray arrayWithObject:pet.name.length ? pet.name : kLang(@"pet_unknown")];
    if (![type isEqualToString:self.title.text] && type.length) [parts addObject:type];
    NSString *repeat = PPRemRepeatDisplayText(rem.repeatRule);
    [parts addObject:repeat.length ? repeat : kLang(@"inbox_tags_once")];
    self.detail.text = [parts componentsJoinedByString:@" · "];
    self.toggle.on = rem.enabled;
    self.toggle.enabled = !pending;
    self.editButton.enabled = !pending;
    self.toggle.accessibilityCustomActions = self.editButton || pending ? nil : @[
        [[UIAccessibilityCustomAction alloc] initWithName:kLang(@"Edit") target:self selector:@selector(pp_accessibilityEdit:)]
    ];
    self.toggle.accessibilityLabel = [@[self.title.text, self.detail.text, self.time.text] componentsJoinedByString:@", "];
    self.undoButton.hidden = !undo || pending;
    self.undoButton.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", kLang(@"Undo"), self.title.text];
    self.editButton.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", kLang(@"Edit"), self.title.text];
}

- (BOOL)pp_accessibilityEdit:(UIAccessibilityCustomAction *)action {
    if (!self.onOpen) return NO;
    self.onOpen();
    return YES;
}

- (void)pp_changed { if (self.onToggle) self.onToggle(self.toggle.on); }
- (void)pp_edit { if (self.onOpen) self.onOpen(); }
- (void)pp_undo { if (self.onUndo) self.onUndo(); }

- (void)prepareForReuse {
    [super prepareForReuse];
    [[PPImageLoaderManager shared] cancelImageLoadForImageView:self.portrait];
    self.onToggle = nil;
    self.onOpen = nil;
    self.onUndo = nil;
}

@end

// ─── Empty State ───────────────────────────────────────────

static UIButton * PPRemBuildActionButton(NSString *title, NSString *symbolName, BOOL primary) {
    UIButtonConfiguration *configuration = primary
        ? [UIButtonConfiguration filledButtonConfiguration]
        : [UIButtonConfiguration tintedButtonConfiguration];
    configuration.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    configuration.imagePlacement = NSDirectionalRectEdgeLeading;
    configuration.imagePadding = PPSpaceSM;
    configuration.titleLineBreakMode = NSLineBreakByWordWrapping;
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceBase, PPSpaceMD, PPSpaceBase);
    configuration.image = [UIImage systemImageNamed:symbolName
                                  withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16.0
                                                                                                   weight:UIImageSymbolWeightSemibold]];
    configuration.title = title ?: @"";
    configuration.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id> *(
        NSDictionary<NSAttributedStringKey, id> *incomingAttributes) {
        NSMutableDictionary<NSAttributedStringKey, id> *attributes = incomingAttributes.mutableCopy;
        attributes[NSFontAttributeName] = PPRemScaledFont([GM boldFontWithSize:PPFontSubheadline], UIFontTextStyleHeadline);
        return attributes.copy;
    };
    configuration.baseForegroundColor = primary ? UIColor.whiteColor : AppPrimaryClr;
    configuration.baseBackgroundColor = primary
        ? AppPrimaryClr
        : [AppPrimaryClr colorWithAlphaComponent:0.10];

    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:(primary ? PPButtonHeightLG : PPButtonHeightMD)].active = YES;
    return button;
}

@interface PPReminderEmptyCell : UITableViewCell
@property (nonatomic, strong) UIView *cardContainer;
@property (nonatomic, strong) UIImageView *stateIconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIButton *primaryButton;
@property (nonatomic, strong) UIButton *secondaryButton;
@property (nonatomic, copy) void (^onAdd)(void);
@property (nonatomic, copy) void (^onOpenPets)(void);
@property (nonatomic, copy) void (^onStartType)(PPPetReminderType type);
@property (nonatomic, strong) UIStackView *quickStartStack;
- (void)configureWithAddAction:(void (^)(void))addAction openPetsAction:(void (^)(void))openPetsAction;
- (void)configureForErrorWithRetryAction:(void (^)(void))retryAction;
@end

@implementation PPReminderEmptyCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;

    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;

    _cardContainer = [UIView new];
    _cardContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _cardContainer.backgroundColor = UIColor.clearColor;
    [self.contentView addSubview:_cardContainer];

    _titleLabel = [UILabel new];
    _titleLabel.font = PPRemScaledFont([GM boldFontWithSize:30], UIFontTextStyleTitle1);
    _titleLabel.textColor = AppPrimaryTextClr;
    _titleLabel.numberOfLines = 0;
    _titleLabel.adjustsFontForContentSizeCategory = YES;
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

    _subtitleLabel = [UILabel new];
    _subtitleLabel.font = PPRemScaledFont([GM MidFontWithSize:PPFontBody], UIFontTextStyleBody);
    _subtitleLabel.textColor = AppSecondaryTextClr;
    _subtitleLabel.numberOfLines = 0;
    _subtitleLabel.adjustsFontForContentSizeCategory = YES;

    UILabel *startLabel = [UILabel new];
    startLabel.text = kLang(@"pet_agenda_start");
    startLabel.font = PPRemScaledFont([GM boldFontWithSize:PPFontHeadline], UIFontTextStyleHeadline);
    startLabel.textColor = AppPrimaryTextClr;
    startLabel.numberOfLines = 0;
    startLabel.adjustsFontForContentSizeCategory = YES;
    startLabel.accessibilityTraits = UIAccessibilityTraitHeader;

    _quickStartStack = [[UIStackView alloc] initWithArrangedSubviews:@[startLabel]];
    _quickStartStack.axis = UILayoutConstraintAxisVertical;
    _quickStartStack.spacing = PPSpaceSM;
    for (NSNumber *number in @[@(PPPetReminderTypeVaccination), @(PPPetReminderTypeFood), @(PPPetReminderTypeAppointment)]) {
        PPPetReminderType type = number.integerValue;
        PPPetReminder *draft = [PPPetReminder new];
        draft.type = type;
        UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
        config.title = [draft displayTypeText];
        config.image = [UIImage systemImageNamed:PPRemTypeSymbolName(type)];
        config.imagePlacement = NSDirectionalRectEdgeLeading;
        config.imagePadding = PPSpaceBase;
        config.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceBase, PPSpaceBase, PPSpaceBase, PPSpaceBase);
        config.baseForegroundColor = AppPrimaryTextClr;
        config.background.backgroundColor = PPPetsUISurfaceColor();
        config.background.cornerRadius = 16;
        config.titleLineBreakMode = NSLineBreakByWordWrapping;
        config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey,id> *(NSDictionary<NSAttributedStringKey,id> *incoming) {
            NSMutableDictionary *attributes = incoming.mutableCopy;
            attributes[NSFontAttributeName] = PPRemScaledFont([GM boldFontWithSize:PPFontHeadline], UIFontTextStyleHeadline);
            return attributes.copy;
        };
        UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:nil];
        button.tag = type;
        button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
        button.titleLabel.numberOfLines = 0;
        button.titleLabel.adjustsFontForContentSizeCategory = YES;
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:56].active = YES;
        [button addTarget:self action:@selector(pp_typeTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_quickStartStack addArrangedSubview:button];
    }

    _primaryButton = PPRemBuildActionButton(kLang(@"pet_reminder_add"), @"plus", YES);
    [_primaryButton addTarget:self action:@selector(pp_addTapped) forControlEvents:UIControlEventTouchUpInside];
    _secondaryButton = PPRemBuildActionButton(kLang(@"pet_profiles_title"), @"pawprint", NO);
    UIButtonConfiguration *secondary = [UIButtonConfiguration plainButtonConfiguration];
    secondary.title = kLang(@"pet_profiles_title");
    secondary.image = [UIImage systemImageNamed:@"pawprint"];
    secondary.imagePadding = PPSpaceSM;
    secondary.baseForegroundColor = AppPrimaryClr;
    _secondaryButton.configuration = secondary;
    [_secondaryButton addTarget:self action:@selector(pp_petsTapped) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _subtitleLabel, _quickStartStack, _primaryButton, _secondaryButton]];
    if ([reuseIdentifier isEqualToString:kRemInboxEmptyID]) {
        _stateIconView = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"HomeCompanionPassport"]];
        _stateIconView.contentMode = UIViewContentModeScaleAspectFit;
        _stateIconView.isAccessibilityElement = NO;
        NSLayoutConstraint *artHeight = [_stateIconView.heightAnchor constraintEqualToConstant:114];
        artHeight.priority = 999;
        artHeight.active = YES;
        [stack insertArrangedSubview:_stateIconView atIndex:0];
        _titleLabel.font = PPRemScaledFont([GM boldFontWithSize:22], UIFontTextStyleTitle2);
    }
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = PPSpaceSM;
    [stack setCustomSpacing:PPSpaceLG afterView:_subtitleLabel];
    [stack setCustomSpacing:PPSpaceLG afterView:_quickStartStack];
    [_cardContainer addSubview:stack];

    NSLayoutConstraint *preferredWidth = PPRemPreferredCardWidth(_cardContainer, self.contentView, PPScreenMargin);
    [NSLayoutConstraint activateConstraints:@[
        [_cardContainer.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:PPSpaceLG],
        [_cardContainer.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-PPSpaceBase],
        [_cardContainer.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
        [_cardContainer.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.leadingAnchor constant:PPScreenMargin],
        [_cardContainer.trailingAnchor constraintLessThanOrEqualToAnchor:self.contentView.trailingAnchor constant:-PPScreenMargin],
        [_cardContainer.widthAnchor constraintLessThanOrEqualToConstant:560.0], preferredWidth,
        [stack.topAnchor constraintEqualToAnchor:_cardContainer.topAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:_cardContainer.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:_cardContainer.trailingAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:_cardContainer.bottomAnchor],
    ]];
    return self;
}

- (void)configureWithAddAction:(void (^)(void))addAction openPetsAction:(void (^)(void))openPetsAction {
    self.onAdd = addAction;
    self.onOpenPets = openPetsAction;
    self.quickStartStack.hidden = NO;
    self.primaryButton.hidden = YES; // Generic add remains in the navigation bar.
    self.titleLabel.text = kLang(@"pet_agenda_empty_title");
    self.subtitleLabel.text = kLang(@"pet_agenda_empty_detail");
    self.titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.cardContainer.semanticContentAttribute = PPPetsCurrentSemanticAttribute();
    self.secondaryButton.hidden = NO;
    if (self.stateIconView) {
        self.stateIconView.hidden = PPRemUsesAccessibilityLayout(self.traitCollection);
        self.titleLabel.textAlignment = self.subtitleLabel.textAlignment = NSTextAlignmentCenter;
    }

    UIButtonConfiguration *primaryConfiguration = self.primaryButton.configuration;
    primaryConfiguration.title = kLang(@"pet_reminder_add") ?: @"Add Reminder";
    primaryConfiguration.image = [UIImage systemImageNamed:@"plus.circle.fill"];
    self.primaryButton.configuration = primaryConfiguration;
    self.primaryButton.accessibilityLabel = primaryConfiguration.title;

    UIButtonConfiguration *secondaryConfiguration = self.secondaryButton.configuration;
    secondaryConfiguration.title = kLang(@"pet_profiles_title") ?: @"Pet Profiles";
    self.secondaryButton.configuration = secondaryConfiguration;
    self.secondaryButton.accessibilityLabel = secondaryConfiguration.title;
}

- (void)configureForErrorWithRetryAction:(void (^)(void))retryAction {
    self.stateIconView.hidden = YES;
    self.onAdd = retryAction;
    self.onOpenPets = nil;
    self.quickStartStack.hidden = YES;
    self.primaryButton.hidden = NO;
    self.titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.titleLabel.text = kLang(@"pet_reminders_error_title") ?: @"Couldn't Load Reminders";
    self.subtitleLabel.text = kLang(@"pet_reminders_error_subtitle") ?: @"Check your connection, then try again.";
    self.cardContainer.semanticContentAttribute = PPPetsCurrentSemanticAttribute();
    self.secondaryButton.hidden = YES;

    UIButtonConfiguration *configuration = self.primaryButton.configuration;
    configuration.title = kLang(@"empty_retry_button") ?: @"Refresh";
    configuration.image = [UIImage systemImageNamed:@"arrow.clockwise"];
    self.primaryButton.configuration = configuration;
    self.primaryButton.accessibilityLabel = configuration.title;
}

- (void)pp_typeTapped:(UIButton *)sender { if (self.onStartType) self.onStartType(sender.tag); }
- (void)pp_addTapped { if (self.onAdd) self.onAdd(); }
- (void)pp_petsTapped { if (self.onOpenPets) self.onOpenPets(); }

- (void)prepareForReuse {
    [super prepareForReuse];
    self.onAdd = nil;
    self.onOpenPets = nil;
    self.onStartType = nil;
}


@end

// ─── View Controller ──────────────────────────────────────

@interface PPPetRemindersViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<PPPetReminder *> *reminders;
@property (nonatomic, strong) NSDictionary<NSString *, PPPetProfile *> *petMap;
@property (nonatomic, strong) NSError *loadError;
@property (nonatomic, strong) NSError *profileLoadError;
@property (nonatomic, assign) BOOL isLoading;
@property (nonatomic, assign) BOOL profileRequestInFlight;
@property (nonatomic, assign) BOOL hasAppearedOnce;
@property (nonatomic, assign) NSUInteger reloadGeneration;
@property (nonatomic, strong) UIView *summaryRoot;
@property (nonatomic, strong) UILabel *agendaDateLabel;
@property (nonatomic, strong) NSArray<NSArray<PPPetReminder *> *> *agendaSections;
@property (nonatomic, strong) UIStackView *summaryStack;
@property (nonatomic, strong) PPReminderMetricView *activeMetricView;
@property (nonatomic, strong) PPReminderMetricView *petMetricView;
@property (nonatomic, strong) UITapGestureRecognizer *petMetricRetryRecognizer;
@property (nonatomic, strong) UIScrollView *petFilter;
@property (nonatomic, strong) UIStackView *petButtons;
@property (nonatomic, strong) NSArray<PPPetProfile *> *filterPets;
@property (nonatomic, copy) NSString *selectedInboxPetID;
@property (nonatomic, strong) UIStackView *templateButtons;
@property (nonatomic, strong) UIStackView *templateFooter;
@property (nonatomic, strong) NSMutableSet<NSString *> *pendingToggles;
@property (nonatomic, copy) NSString *inboxOwnerID;
@property (nonatomic, strong) UIStackView *inboxHeader;
@property (nonatomic, weak) UIButton *filterToReveal;
@property (nonatomic, weak) PPPetReminder *undoReminder;
@end

static NSString *const kRemCardID  = @"PPReminderCardCell";
static NSString *const kRemSkelID  = @"PPReminderSkeletonCell";
static NSString *const kRemEmptyID = @"PPReminderEmptyCell";

@implementation PPPetRemindersViewController

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title     = kLang(@"pet_reminders_tab") ?: @"Pet Reminders";
    self.reminders = @[];
    self.petMap    = @{};
    self.isLoading = YES;

    // Nav — AddressFormVC style
    UIButton *backBtn = [self pp_ButtonWithSystemName:PPChevronName action:@selector(pp_handleBack)];
    self.navigationItem.leftBarButtonItem = [PPAuthScaffoldView standaloneNavigationItemWithButton:backBtn];
    UIButton *addBtn = [self pp_ButtonWithSystemName:@"plus" action:@selector(pp_addReminder)];
    self.navigationItem.rightBarButtonItem = [PPAuthScaffoldView standaloneNavigationItemWithButton:addBtn];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource       = self;
    self.tableView.delegate         = self;
    self.tableView.backgroundColor  = UIColor.clearColor;
    self.tableView.separatorStyle   = UITableViewCellSeparatorStyleNone;
    self.tableView.rowHeight        = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 124.0;
    self.tableView.contentInset     = UIEdgeInsetsMake(PPSpaceXS, 0.0, PPSpaceXL, 0.0);
    self.tableView.scrollIndicatorInsets = self.tableView.contentInset;
    self.tableView.showsVerticalScrollIndicator = NO;
    self.tableView.alwaysBounceVertical = YES;
    self.tableView.semanticContentAttribute = PPPetsCurrentSemanticAttribute();
    if (@available(iOS 15.0, *)) {
        self.tableView.sectionHeaderTopPadding = 0.0;
    }
    
    if (self.usesInboxTags) {
        self.pendingToggles = [NSMutableSet set];
        [self.tableView registerClass:PPReminderTagCell.class forCellReuseIdentifier:kRemLeadID];
        [self.tableView registerClass:PPReminderTagCell.class forCellReuseIdentifier:kRemTagID];
    }
    [self.tableView registerClass:PPReminderCardCell.class     forCellReuseIdentifier:kRemCardID];
    [self.tableView registerClass:PPReminderSkeletonCell.class forCellReuseIdentifier:kRemSkelID];
    [self.tableView registerClass:PPReminderEmptyCell.class    forCellReuseIdentifier:(self.usesInboxTags ? kRemInboxEmptyID : kRemEmptyID)];
    [self.view addSubview:self.tableView];

    [self pp_buildSummaryHeader];
    [self pp_applyCanvasBackground];
    [self pp_refreshSummaryHeaderContent];

    UIRefreshControl *rc = [UIRefreshControl new];
    [rc addTarget:self action:@selector(pp_pullRefresh) forControlEvents:UIControlEventValueChanged];
    rc.tintColor = AppPrimaryClr;
    self.tableView.refreshControl = rc;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.view.semanticContentAttribute      = PPPetsCurrentSemanticAttribute();
    self.tableView.semanticContentAttribute = PPPetsCurrentSemanticAttribute();
    [self pp_applyCanvasBackground];
    [self pp_reload];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self pp_applyCanvasBackground];
    [self pp_updateSummaryHeaderLayout];
    [self pp_layoutTemplates];
    [self pp_revealPetFilter];
}

#pragma mark - Appearance

- (void)pp_applyCanvasBackground {
    if (self.usesInboxTags) {
        self.view.backgroundColor = PPInboxPalette.canvas;
    } else {
        PPPetsApplyCanvasBackground(self, self.tableView);
    }
}

- (void)pp_buildSummaryHeader {
    UIView *root = [UIView new];
    root.backgroundColor = UIColor.clearColor;

    PPReminderMetricView *activeMetric = [[PPReminderMetricView alloc] initWithSymbolName:@"bell.fill"
                                                                              accentColor:AppPrimaryClr];
    PPReminderMetricView *petMetric = [[PPReminderMetricView alloc] initWithSymbolName:@"pawprint.fill"
                                                                           accentColor:AppSecondaryTextClr];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[activeMetric, petMetric]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.alignment = UIStackViewAlignmentFill;
    stack.distribution = UIStackViewDistributionFillEqually;
    stack.spacing = PPSpaceSM;
    UILabel *dateLabel = [UILabel new];
    dateLabel.font = PPRemScaledFont([GM MidFontWithSize:PPFontSubheadline], UIFontTextStyleSubheadline);
    dateLabel.textColor = AppPrimaryClr;
    dateLabel.numberOfLines = 0;
    dateLabel.adjustsFontForContentSizeCategory = YES;
    self.agendaDateLabel = dateLabel;

    UILabel *agendaTitle = [UILabel new];
    agendaTitle.text = kLang(@"pet_agenda_title");
    agendaTitle.font = PPRemScaledFont([GM boldFontWithSize:34], UIFontTextStyleLargeTitle);
    agendaTitle.textColor = AppPrimaryTextClr;
    agendaTitle.numberOfLines = 0;
    agendaTitle.adjustsFontForContentSizeCategory = YES;
    agendaTitle.accessibilityTraits = UIAccessibilityTraitHeader;

    UIView *rule = [UIView new];
    rule.backgroundColor = PPPetsUISurfaceBorderColor();
    [rule.heightAnchor constraintEqualToConstant:1].active = YES;
    rule.isAccessibilityElement = NO;

    UIStackView *header;
    if (self.usesInboxTags) {
        self.petFilter = [UIScrollView new];
        self.petFilter.showsHorizontalScrollIndicator = NO;
        self.petFilter.alwaysBounceVertical = NO;
        self.petButtons = [UIStackView new];
        self.petButtons.translatesAutoresizingMaskIntoConstraints = NO;
        self.petButtons.spacing = PPSpaceSM;
        [self.petFilter addSubview:self.petButtons];
        UILayoutGuide *guide = self.petFilter.contentLayoutGuide;
        [NSLayoutConstraint activateConstraints:@[
            [self.petButtons.topAnchor constraintEqualToAnchor:guide.topAnchor],
            [self.petButtons.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor],
            [self.petButtons.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor],
            [self.petButtons.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor],
            [self.petButtons.heightAnchor constraintEqualToAnchor:self.petFilter.frameLayoutGuide.heightAnchor]
        ]];
        dateLabel.textColor = PPInboxPalette.secondary;
        dateLabel.textAlignment = NSTextAlignmentCenter;
        header = [[UIStackView alloc] initWithArrangedSubviews:@[self.petFilter]];
        self.inboxHeader = header;
    } else {
        header = [[UIStackView alloc] initWithArrangedSubviews:@[dateLabel, agendaTitle, stack, rule]];
    }
    header.translatesAutoresizingMaskIntoConstraints = NO;
    header.axis = UILayoutConstraintAxisVertical;
    header.spacing = PPSpaceSM;
    [root addSubview:header];

    NSLayoutConstraint *preferredWidth = PPRemPreferredCardWidth(header, root, PPScreenMargin);
    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:root.topAnchor constant:PPSpaceSM],
        [header.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-PPSpaceSM],
        [header.centerXAnchor constraintEqualToAnchor:root.centerXAnchor],
        [header.leadingAnchor constraintGreaterThanOrEqualToAnchor:root.leadingAnchor constant:PPScreenMargin],
        [header.trailingAnchor constraintLessThanOrEqualToAnchor:root.trailingAnchor constant:-PPScreenMargin],
        [header.widthAnchor constraintLessThanOrEqualToConstant:680.0],
        preferredWidth,
    ]];

    self.summaryRoot = root;
    self.summaryStack = stack;
    self.activeMetricView = activeMetric;
    self.petMetricView = petMetric;
    UITapGestureRecognizer *retryRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                                                      action:@selector(pp_retryProfileLoad)];
    retryRecognizer.enabled = NO;
    [petMetric addGestureRecognizer:retryRecognizer];
    self.petMetricRetryRecognizer = retryRecognizer;
    [self pp_updateSummaryAxis];
    self.tableView.tableHeaderView = root;
}

// The filter is a projection of the loaded agenda. It never narrows the fetch
// or changes the standalone profile screen's persistent scope.
- (UIButton *)pp_filterButtonForPet:(PPPetProfile *)pet {
    PPReminderPetButton *button = [PPReminderPetButton new];
    button.layer.cornerRadius = 22;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    NSString *name = pet ? (pet.name.length ? pet.name : kLang(@"pet_unknown")) : kLang(@"inbox_tags_all");
    UILabel *label = PPRemTagLabel([GM boldFontWithSize:17], UIFontTextStyleCallout, PPInboxPalette.ink);
    label.text = name;
    UIImageView *icon = [UIImageView new];
    icon.layer.cornerRadius = 14;
    icon.clipsToBounds = YES;
    PPRemLoadPortrait(icon, pet, @"pawprint.fill");
    UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label]];
    content.userInteractionEnabled = NO;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.spacing = 7;
    content.alignment = UIStackViewAlignmentCenter;
    [button addSubview:content];
    button.portrait = icon;
    button.caption = label;
    [NSLayoutConstraint activateConstraints:@[
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        [button.widthAnchor constraintLessThanOrEqualToConstant:240],
        [icon.widthAnchor constraintEqualToConstant:28],
        [icon.heightAnchor constraintEqualToConstant:28],
        [content.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:9],
        [content.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-14],
        [content.topAnchor constraintEqualToAnchor:button.topAnchor constant:8],
        [content.bottomAnchor constraintEqualToAnchor:button.bottomAnchor constant:-8]
    ]];
    button.accessibilityLabel = pet ? name : kLang(@"pet_care_all_pets");
    button.tag = self.petButtons.arrangedSubviews.count;
    button.accessibilityIdentifier = [NSString stringWithFormat:@"notificationsHub.pet.%ld", (long)button.tag];
    [button addTarget:self action:@selector(pp_selectPet:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)pp_refreshPetFilter {
    if (!self.petFilter) return;
    if (!self.petMap.count || self.scopedPetID.length) {
        for (UIView *button in self.petButtons.arrangedSubviews) [button removeFromSuperview];
        self.filterPets = nil;
        self.petFilter.hidden = YES;
        return;
    }
    self.petFilter.hidden = NO;
    BOOL rebuilt = !self.filterPets;
    if (rebuilt) {
        for (UIView *button in self.petButtons.arrangedSubviews) [button removeFromSuperview];
        self.filterPets = [self.petMap.allValues sortedArrayUsingComparator:^NSComparisonResult(PPPetProfile *a, PPPetProfile *b) {
            NSComparisonResult result = [(a.name ?: @"") localizedStandardCompare:b.name ?: @""];
            return result == NSOrderedSame ? [a.petID compare:b.petID] : result;
        }];
        [self.petButtons addArrangedSubview:[self pp_filterButtonForPet:nil]];
        for (PPPetProfile *pet in self.filterPets) {
            [self.petButtons addArrangedSubview:[self pp_filterButtonForPet:pet]];
        }
    }
    UIButton *selected = nil;
    for (PPReminderPetButton *button in self.petButtons.arrangedSubviews) {
        BOOL picked = button.tag == 0 ? !self.selectedInboxPetID.length
            : [self.filterPets[button.tag - 1].petID isEqualToString:self.selectedInboxPetID];
        button.selected = picked;
        if (picked) selected = button;
    }
    self.filterToReveal = selected;
}

- (void)pp_selectPet:(UIButton *)sender {
    if (sender.tag < 0 || sender.tag > (NSInteger)self.filterPets.count) return;
    self.selectedInboxPetID = sender.tag ? self.filterPets[sender.tag - 1].petID : nil;
    [self pp_rebuildAgendaSections];
    [self pp_refreshSummaryHeaderContent];
    [self.tableView reloadData];
    [self pp_updateEmptyState];
}

- (void)pp_layoutTemplates {
    if (!self.templateFooter) return;
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (width <= 0) return;
    UIStackView *stack = self.templateFooter;
    self.templateButtons.axis = width < 370 || PPRemUsesAccessibilityLayout(self.traitCollection)
        ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    CGFloat margin = MAX(PPScreenMargin, (width - 680) / 2);
    stack.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(14, margin, 12, margin);
    CGSize fitting = [stack systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                       withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGRect frame = CGRectMake(0, 0, width, ceil(fitting.height));
    if (!CGSizeEqualToSize(stack.frame.size, frame.size) || self.tableView.tableFooterView != stack) {
        stack.frame = frame;
        self.tableView.tableFooterView = stack;
    }
}

- (void)pp_templateTapped:(UIButton *)sender {
    [self pp_startReminderType:sender.tag];
}

- (void)pp_refreshSummaryHeaderContent {
    if (!self.summaryRoot) return;
    if (!self.usesInboxTags) self.agendaDateLabel.text = PPRemAgendaDate([NSDate date], NO);
    self.summaryRoot.semanticContentAttribute = PPPetsCurrentSemanticAttribute();

    BOOL hidesSummary = (self.isLoading && self.reminders.count == 0) || self.loadError != nil;
    if (self.usesInboxTags && !self.profileRequestInFlight && !self.profileLoadError && !self.petMap.count) {
        hidesSummary = YES;
        [self pp_refreshPetFilter];
        self.agendaDateLabel.hidden = YES;
    }
    self.summaryRoot.hidden = hidesSummary;
    if (hidesSummary) {
        if (self.tableView.tableHeaderView == self.summaryRoot) self.tableView.tableHeaderView = nil;
        return;
    }

    NSInteger activeCount = 0;
    for (PPPetReminder *reminder in self.reminders) {
        if (self.selectedInboxPetID.length && ![reminder.petID isEqualToString:self.selectedInboxPetID]) continue;
        if (reminder.enabled) activeCount += 1;
    }

    NSString *activeCaption = activeCount == 1
        ? (kLang(@"pet_reminder_active_single") ?: @"active")
        : (kLang(@"pet_reminder_active_plural") ?: @"active");
    [self.activeMetricView configureWithValue:[NSString stringWithFormat:@"%ld", (long)activeCount]
                                       caption:activeCaption];

    if (self.profileRequestInFlight && self.petMap.count == 0) {
        self.petMetricView.iconView.image = [UIImage systemImageNamed:@"arrow.clockwise"];
        [self.petMetricView configureWithValue:@"-"
                                        caption:(kLang(@"please_wait") ?: @"Loading")];
        self.petMetricRetryRecognizer.enabled = NO;
        self.petMetricView.onAccessibilityActivate = nil;
        self.petMetricView.accessibilityTraits = UIAccessibilityTraitUpdatesFrequently;
        self.petMetricView.accessibilityHint = nil;
    } else if (self.profileLoadError) {
        NSString *errorCaption = [NSString stringWithFormat:@"%@ · %@",
                                  (kLang(@"pet_profiles_error_title") ?: @"Pet Profiles Unavailable"),
                                  (kLang(@"empty_retry_button") ?: @"Refresh")];
        self.petMetricView.iconView.image = [UIImage systemImageNamed:@"arrow.clockwise"];
        [self.petMetricView configureWithValue:@"-"
                                        caption:errorCaption];
        self.petMetricRetryRecognizer.enabled = YES;
        __weak typeof(self) ws = self;
        self.petMetricView.onAccessibilityActivate = ^{ [ws pp_retryProfileLoad]; };
        self.petMetricView.accessibilityTraits = UIAccessibilityTraitButton;
        self.petMetricView.accessibilityHint = kLang(@"empty_retry_button") ?: @"Refresh";
    } else {
        self.petMetricView.iconView.image = [UIImage systemImageNamed:@"pawprint.fill"];
        NSInteger petCount = self.petMap.count;
        NSString *petCaption = petCount == 1
            ? (kLang(@"pet_profile_single") ?: @"profile")
            : (kLang(@"pet_profiles_title") ?: @"Pet Profiles");
        [self.petMetricView configureWithValue:[NSString stringWithFormat:@"%ld", (long)petCount]
                                        caption:petCaption];
        self.petMetricRetryRecognizer.enabled = NO;
        self.petMetricView.onAccessibilityActivate = nil;
        self.petMetricView.accessibilityTraits = self.profileRequestInFlight
            ? UIAccessibilityTraitUpdatesFrequently
            : UIAccessibilityTraitNone;
        self.petMetricView.accessibilityHint = self.profileRequestInFlight
            ? (kLang(@"please_wait") ?: @"Loading")
            : nil;
    }
    if (self.usesInboxTags) {
        BOOL showMetrics = self.profileLoadError || (self.profileRequestInFlight && !self.petMap.count);
        if (showMetrics && !self.summaryStack.superview) [self.inboxHeader addArrangedSubview:self.summaryStack];
        if (!showMetrics && self.summaryStack.superview) [self.summaryStack removeFromSuperview];
        self.agendaDateLabel.hidden = showMetrics || !self.reminders.count;
        NSString *summary = [NSString stringWithFormat:@"%ld %@", (long)activeCount, activeCaption];
        if (!self.selectedInboxPetID.length && self.petMap.count) {
            NSString *caption = self.petMap.count == 1 ? kLang(@"pet_profile_single") : kLang(@"pet_profiles_title");
            summary = [summary stringByAppendingFormat:@"  ·  %lu %@", (unsigned long)self.petMap.count, caption];
        }
        self.agendaDateLabel.text = summary;
        [self pp_refreshPetFilter];
    }
    if (self.tableView.tableHeaderView != self.summaryRoot) self.tableView.tableHeaderView = self.summaryRoot;
    [self pp_updateSummaryHeaderLayout];
    [self pp_revealPetFilter];
}

- (void)pp_revealPetFilter {
    UIButton *selected = self.filterToReveal;
    if (!selected || !self.summaryRoot.window || CGRectGetWidth(self.summaryRoot.bounds) <= 0) return;
    [self.summaryRoot layoutIfNeeded];
    [self.petFilter scrollRectToVisible:[selected convertRect:selected.bounds toView:self.petFilter] animated:NO];
    self.filterToReveal = nil;
}

- (void)pp_retryProfileLoad {
    if (self.profileLoadError) [self pp_reload];
}

- (void)pp_updateSummaryAxis {
    BOOL accessibilityLayout = PPRemUsesAccessibilityLayout(self.traitCollection);
    self.summaryStack.axis = accessibilityLayout ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
}

- (void)pp_updateSummaryHeaderLayout {
    if (!self.summaryRoot || self.summaryRoot.hidden) return;

    CGFloat headerWidth = CGRectGetWidth(self.tableView.bounds);
    if (headerWidth <= 0.0) headerWidth = CGRectGetWidth(self.view.bounds);

    [self pp_updateSummaryAxis];
    CGRect bounds = self.summaryRoot.bounds;
    bounds.size.width = headerWidth;
    self.summaryRoot.bounds = bounds;
    CGFloat headerHeight = [self.summaryRoot systemLayoutSizeFittingSize:CGSizeMake(headerWidth, UILayoutFittingCompressedSize.height)
                                   withHorizontalFittingPriority:UILayoutPriorityRequired
                                         verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height;

    CGRect frame = self.summaryRoot.frame;
    if (ABS(frame.size.width - headerWidth) <= 0.5 && ABS(frame.size.height - headerHeight) <= 0.5) {
        if (self.tableView.tableHeaderView != self.summaryRoot) self.tableView.tableHeaderView = self.summaryRoot;
        return;
    }
    frame.size.width = headerWidth;
    frame.size.height = headerHeight;
    self.summaryRoot.frame = frame;
    self.tableView.tableHeaderView = self.summaryRoot;
}

#pragma mark - Data

- (void)pp_reload {
    NSString *ownerID = FIRAuth.auth.currentUser.uid ?: @"";
    if (self.usesInboxTags && ![ownerID isEqualToString:self.inboxOwnerID]) {
        self.inboxOwnerID = ownerID;
        self.reminders = @[];
        self.agendaSections = @[];
        self.petMap = @{};
        self.filterPets = nil;
        self.selectedInboxPetID = nil;
        [self.pendingToggles removeAllObjects];
        [self pp_updateEmptyState];
    }
    NSUInteger generation = ++self.reloadGeneration;
    self.loadError = nil;
    self.profileLoadError = nil;
    self.profileRequestInFlight = YES;
    if (!self.tableView.refreshControl.isRefreshing && self.reminders.count == 0) {
        self.isLoading = YES;
        [self.tableView reloadData];
    }
    [self pp_refreshSummaryHeaderContent];

    dispatch_group_t grp = dispatch_group_create();
    __block NSArray<PPPetReminder *> *loaded     = @[];
    __block NSArray<PPPetProfile *>  *loadedPets = @[];
    __block NSError *reminderError = nil;
    __block NSError *petError = nil;

    dispatch_group_enter(grp);
    [[UserManager sharedManager] fetchPetRemindersForCurrentUserWithCompletion:^(NSArray<PPPetReminder *> *r, NSError *e) {
        loaded = r ?: @[];
        reminderError = e;
        dispatch_group_leave(grp);
    }];

    dispatch_group_enter(grp);
    [[UserManager sharedManager] fetchPetProfilesForCurrentUserWithCompletion:^(NSArray<PPPetProfile *> *p, NSError *e) {
        loadedPets = p ?: @[];
        petError = e;
        dispatch_group_leave(grp);
    }];

    __weak typeof(self) ws = self;
    dispatch_group_notify(grp, dispatch_get_main_queue(), ^{
        if (!ws || ws.reloadGeneration != generation) return;
        if (ws.usesInboxTags && ![ownerID isEqualToString:(FIRAuth.auth.currentUser.uid ?: @"")]) {
            [ws pp_reload];
            return;
        }
        [ws.tableView.refreshControl endRefreshing];
        ws.isLoading = NO;
        ws.profileRequestInFlight = NO;
        ws.profileLoadError = petError;

        if (!petError) {
            NSMutableDictionary *map = [NSMutableDictionary dictionary];
            for (PPPetProfile *p in loadedPets) {
                if (p.petID.length) map[p.petID] = p;
            }
            ws.petMap = map.copy;
            ws.filterPets = nil;
            if (ws.selectedInboxPetID.length && !ws.petMap[ws.selectedInboxPetID]) ws.selectedInboxPetID = nil;
        }

        if (reminderError) {
            if (ws.reminders.count == 0) {
                ws.loadError = reminderError;
            } else {
                [PPHUD showError:(kLang(@"SomethingWentWrong") ?: @"Error") subtitle:reminderError.localizedDescription];
            }
        } else {
            ws.undoReminder = nil;
            if (ws.scopedPetID.length) {
                NSString *petID = ws.scopedPetID;
                ws.reminders = [loaded filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(PPPetReminder *reminder, NSDictionary *bindings) {
                    return [reminder.petID isEqualToString:petID];
                }]];
            } else { ws.reminders = loaded; }
        }
        [ws pp_rebuildAgendaSections];
        [ws pp_refreshSummaryHeaderContent];
        [ws.tableView reloadData];
        [ws pp_updateEmptyState];
    });
}

- (void)pp_pullRefresh { [self pp_reload]; }

- (void)pp_updateEmptyState {
    if (!self.usesInboxTags) return;
    if (!self.agendaSections.count || self.isLoading || self.loadError) {
        self.tableView.tableFooterView = nil; // The empty cell already contains all three templates.
        self.templateButtons = nil;
        self.templateFooter = nil;
        return;
    }
    if (!self.templateButtons) {
        UIStackView *stack = [UIStackView new];
        stack.spacing = 8;
        stack.distribution = UIStackViewDistributionFillEqually;
        for (NSNumber *number in @[@(PPPetReminderTypeVaccination), @(PPPetReminderTypeFood), @(PPPetReminderTypeAppointment)]) {
            PPPetReminder *draft = [PPPetReminder new];
            draft.type = number.integerValue;
            UIButton *button = PPRemBuildActionButton(draft.displayTypeText, PPRemTypeSymbolName(draft.type), NO);
            UIButtonConfiguration *config = button.configuration;
            config.baseBackgroundColor = PPInboxPalette.card;
            config.baseForegroundColor = PPInboxPalette.ink;
            config.contentInsets = NSDirectionalEdgeInsetsMake(10, 5, 10, 5);
            config.imagePlacement = NSDirectionalRectEdgeTop;
            button.configuration = config;
            button.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", kLang(@"pet_reminder_add"), draft.displayTypeText];
            button.tag = draft.type;
            [button addTarget:self action:@selector(pp_templateTapped:) forControlEvents:UIControlEventTouchUpInside];
            [stack addArrangedSubview:button];
        }
        self.templateButtons = stack;
        self.templateFooter = [[UIStackView alloc] initWithArrangedSubviews:@[stack, self.agendaDateLabel]];
        self.templateFooter.axis = UILayoutConstraintAxisVertical;
        self.templateFooter.spacing = PPSpaceBase;
        self.templateFooter.layoutMarginsRelativeArrangement = YES;
    }
    [self pp_layoutTemplates];
}

#pragma mark - Actions

- (void)pp_handleBack {
    if (self.navigationController.viewControllers.count > 1) {
        [self.navigationController popViewControllerAnimated:YES];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

- (void)pp_addReminder {
    NSString *petID = self.scopedPetID.length ? self.scopedPetID : self.selectedInboxPetID;
    PPReminderEditorViewController *ed = petID.length
      ? [[PPReminderEditorViewController alloc] initWithNewReminderType:PPPetReminderTypeVaccination petID:petID]
      : [[PPReminderEditorViewController alloc] initWithReminder:nil];
    [self.navigationController pushViewController:ed animated:YES];
}

- (void)pp_startReminderType:(PPPetReminderType)type {
    NSString *petID = self.scopedPetID.length ? self.scopedPetID : self.selectedInboxPetID;
    PPReminderEditorViewController *editor = [[PPReminderEditorViewController alloc] initWithNewReminderType:type petID:petID];
    [self.navigationController pushViewController:editor animated:YES];
}

- (void)pp_openPets {
    PPPetProfilesViewController *vc = [PPPetProfilesViewController new];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)pp_openReminder:(PPPetReminder *)reminder {
    if (!reminder || [self.pendingToggles containsObject:reminder.reminderID]) return;
    if (self.usesInboxTags && ![self.inboxOwnerID isEqualToString:FIRAuth.auth.currentUser.uid]) return;
    PPReminderEditorViewController *editor = [[PPReminderEditorViewController alloc] initWithReminder:reminder];
    [self.navigationController pushViewController:editor animated:YES];
}

- (void)pp_deleteReminderAtIndex:(NSInteger)idx {
    if (idx < 0 || idx >= (NSInteger)self.reminders.count) return;
    PPPetReminder *rem = self.reminders[idx];
    if ([self.pendingToggles containsObject:rem.reminderID]) return;
    NSString *owner = self.inboxOwnerID;

    __weak typeof(self) ws = self;
    [PPAlertHelper showConfirmationIn:self
                                title:kLang(@"pet_reminder_delete_title") ?: @"Delete Reminder"
                             subtitle:kLang(@"pet_reminder_delete_msg") ?: @"Are you sure you want to delete this reminder?"
                        confirmButton:kLang(@"Delete") ?: @"Delete"
                         cancelButton:kLang(@"Cancel") ?: @"Cancel"
                                 icon:[UIImage systemImageNamed:@"trash.circle.fill"]
                         confirmBlock:^(__unused NSString *t, __unused BOOL c) {
        if (!ws || (ws.usesInboxTags && (![owner isEqualToString:FIRAuth.auth.currentUser.uid]
            || [ws pp_indexForReminder:rem] < 0 || [ws.pendingToggles containsObject:rem.reminderID]))) return;
        [PPHUD showIndeterminateIn:ws.view title:(kLang(@"please_wait") ?: @"Deleting…") subtitle:nil];
        [[UserManager sharedManager] deletePetReminderWithID:rem.reminderID completion:^(NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (error) {
                    [PPHUD showError:(kLang(@"SomethingWentWrong") ?: @"Error") subtitle:error.localizedDescription];
                } else {
                    // Cancel pending local notification
                    [[PPReminderNotificationManager sharedManager] cancelNotificationForReminderID:rem.reminderID];
                    [PPHUD showSuccess:(kLang(@"Done") ?: @"Deleted") subtitle:nil];
                    [ws pp_reload];
                }
            });
        }];
    } cancelBlock:nil];
}

- (void)pp_toggleReminderAtIndex:(NSInteger)idx enabled:(BOOL)enabled {
    [self pp_setReminderAtIndex:idx enabled:enabled allowsUndo:self.usesInboxTags];
}

- (void)pp_setReminderAtIndex:(NSInteger)idx enabled:(BOOL)enabled allowsUndo:(BOOL)allowsUndo {
    if (idx < 0 || idx >= (NSInteger)self.reminders.count) return;
    PPPetReminder *rem = self.reminders[idx];
    NSString *owner = self.inboxOwnerID;
    if (self.usesInboxTags) {
        if (!rem.reminderID.length || ![owner isEqualToString:FIRAuth.auth.currentUser.uid] ||
            [self.pendingToggles containsObject:rem.reminderID] || rem.enabled == enabled) return;
        [self.pendingToggles addObject:rem.reminderID];
        self.undoReminder = nil;
    }
    BOOL previous = rem.enabled;
    rem.enabled = enabled;
    if (self.usesInboxTags) {
        for (PPReminderTagCell *cell in self.tableView.visibleCells) {
            if (![cell isKindOfClass:PPReminderTagCell.class]) continue;
            if ([self pp_reminderAtIndexPath:[self.tableView indexPathForCell:cell]] == rem) {
                cell.toggle.enabled = NO;
                cell.editButton.enabled = NO;
                [cell.toggle setOn:enabled animated:!UIAccessibilityIsReduceMotionEnabled()];
            }
            cell.undoButton.hidden = YES;
        }
    }

    __weak typeof(self) ws = self;
    [[UserManager sharedManager] savePetReminder:rem completion:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (owner && (![owner isEqualToString:FIRAuth.auth.currentUser.uid] ||
                          (ws && ![owner isEqualToString:ws.inboxOwnerID]))) return;
            [ws.pendingToggles removeObject:rem.reminderID];
            if (error) {
                rem.enabled = previous;
                [PPHUD showError:kLang(@"SomethingWentWrong") subtitle:ws.usesInboxTags ? nil : error.localizedDescription];
                if (ws.usesInboxTags) [ws.tableView reloadData];
                [ws pp_reload];
                return;
            }
            [[PPReminderNotificationManager sharedManager] scheduleNotificationForReminder:rem];
            if (ws.usesInboxTags && ![ws.reminders containsObject:rem]) {
                [ws pp_reload];
                return;
            }
            // Only offer undo for the saved instance, never a replacement from a refresh.
            if (allowsUndo) ws.undoReminder = rem;
            [ws pp_refreshSummaryHeaderContent];
            [ws.tableView reloadData];
        });
    }];
}

#pragma mark - UITableViewDataSource

- (void)pp_rebuildAgendaSections {
    NSCalendar *calendar = NSCalendar.currentCalendar;
    NSArray *sorted = [self.reminders sortedArrayUsingComparator:^NSComparisonResult(PPPetReminder *a, PPPetReminder *b) {
        if (!a.fireDate) return b.fireDate ? NSOrderedDescending : NSOrderedSame;
        if (!b.fireDate) return NSOrderedAscending;
        return [a.fireDate compare:b.fireDate];
    }];
    NSMutableArray *sections = [NSMutableArray array];
    NSMutableArray *group = nil;
    NSDate *previousDay = nil;
    for (PPPetReminder *reminder in sorted) {
        if (self.selectedInboxPetID.length && ![reminder.petID isEqualToString:self.selectedInboxPetID]) continue;
        NSDate *day = reminder.fireDate ? [calendar startOfDayForDate:reminder.fireDate] : nil;
        BOOL sameDay = day ? [day isEqualToDate:previousDay] : previousDay == nil;
        // The lead tag carries its own date. The remaining agenda keeps
        // a day heading even when another reminder follows on that same day.
        BOOL followsLead = self.usesInboxTags && sections.count == 1 && group.count == 1;
        if (!group || !sameDay || followsLead) {
            group = [NSMutableArray array];
            [sections addObject:group];
            previousDay = day;
        }
        [group addObject:reminder];
    }
    self.agendaSections = sections.copy;
}

- (PPPetReminder *)pp_reminderAtIndexPath:(NSIndexPath *)path {
    if (!path || self.isLoading || path.section >= (NSInteger)self.agendaSections.count) return nil;
    NSArray *group = self.agendaSections[path.section];
    return path.row < (NSInteger)group.count ? group[path.row] : nil;
}

- (NSInteger)pp_indexForReminder:(PPPetReminder *)reminder {
    if (!reminder) return -1;
    NSUInteger index = [self.reminders indexOfObjectPassingTest:^BOOL(PPPetReminder *candidate, NSUInteger idx, BOOL *stop) {
        return candidate == reminder || (reminder.reminderID.length && [candidate.reminderID isEqualToString:reminder.reminderID]);
    }];
    return index == NSNotFound ? -1 : (NSInteger)index;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.isLoading || !self.agendaSections.count ? 1 : self.agendaSections.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    PPPetReminder *first = [self pp_reminderAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:section]];
    if (!first || (self.usesInboxTags && section == 0)) return nil;
    return self.usesInboxTags ? PPRemInboxDay(first.fireDate) : PPRemAgendaDate(first.fireDate, NO);
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.isLoading) return 5;
    if (!self.agendaSections.count) return 1;
    return section < (NSInteger)self.agendaSections.count ? self.agendaSections[section].count : 0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.isLoading) {
        PPReminderSkeletonCell *cell = [tableView dequeueReusableCellWithIdentifier:kRemSkelID forIndexPath:indexPath];
        [cell configureAsAccessibilityStatus:indexPath.row == 0];
        return cell;
    }

    if (self.agendaSections.count == 0) {
        PPReminderEmptyCell *cell = [tableView dequeueReusableCellWithIdentifier:(self.usesInboxTags ? kRemInboxEmptyID : kRemEmptyID) forIndexPath:indexPath];
        __weak typeof(self) ws = self;
        if (self.loadError) {
            [cell configureForErrorWithRetryAction:^{ [ws pp_reload]; }];
        } else {
            [cell configureWithAddAction:^{ [ws pp_addReminder]; }
                        openPetsAction:^{ [ws pp_openPets]; }];
            if (self.usesInboxTags && self.selectedInboxPetID.length) {
                NSString *pet = self.petMap[self.selectedInboxPetID].name;
                if (pet.length) {
                    cell.titleLabel.text = [NSString stringWithFormat:kLang(@"inbox_tags_no_reminders_for"), pet];
                    cell.subtitleLabel.text = kLang(@"inbox_tags_pet_help");
                }
            }
            cell.onStartType = ^(PPPetReminderType type) { [ws pp_startReminderType:type]; };
        }
        return cell;
    }

    PPPetReminder *rem = [self pp_reminderAtIndexPath:indexPath];
    if (self.usesInboxTags && rem) {
        NSString *identifier = indexPath.section == 0 && indexPath.row == 0 ? kRemLeadID : kRemTagID;
        PPReminderTagCell *tag = [tableView dequeueReusableCellWithIdentifier:identifier forIndexPath:indexPath];
        [tag configureWithReminder:rem pet:(rem.petID.length ? self.petMap[rem.petID] : nil)
                           pending:[self.pendingToggles containsObject:rem.reminderID] undo:self.undoReminder == rem];
        __weak typeof(self) ws = self;
        tag.onToggle = ^(BOOL on) { [ws pp_toggleReminderAtIndex:[ws pp_indexForReminder:rem] enabled:on]; };
        tag.onOpen = ^{ [ws pp_openReminder:rem]; };
        tag.onUndo = ^{
            if (ws.undoReminder == rem) {
                [ws pp_setReminderAtIndex:[ws pp_indexForReminder:rem] enabled:!rem.enabled allowsUndo:NO];
            }
        };
        return tag;
    }
    PPReminderCardCell *cell = [tableView dequeueReusableCellWithIdentifier:kRemCardID forIndexPath:indexPath];
    if (rem) {
        PPPetProfile  *pet = self.petMap[rem.petID];
        [cell configureWithReminder:rem petName:pet.name];
        __weak typeof(self) ws = self;
        cell.onToggle = ^(BOOL on) { [ws pp_toggleReminderAtIndex:[ws pp_indexForReminder:rem] enabled:on]; };
        cell.onOpen = ^{ [ws pp_openReminder:rem]; };
    }
    return cell;
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section {
    if (![view isKindOfClass:UITableViewHeaderFooterView.class]) return;
    UITableViewHeaderFooterView *header = (UITableViewHeaderFooterView *)view;
    header.textLabel.font = PPRemScaledFont([GM boldFontWithSize:PPFontSubheadline], UIFontTextStyleSubheadline);
    header.textLabel.textColor = self.usesInboxTags ? PPInboxPalette.ink : AppSecondaryTextClr;
    header.textLabel.numberOfLines = 0;
    header.textLabel.textAlignment = Language.alignmentForCurrentLanguage;
    header.textLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    header.contentView.backgroundColor = self.usesInboxTags ? PPInboxPalette.canvas : PPPetsUICanvasColor();
}


- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return UITableViewAutomaticDimension;
}

- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.isLoading) return 92.0;
    if (self.agendaSections.count == 0) return 340.0;
    if (self.usesInboxTags && indexPath.section == 0) return 220.0;
    return 124.0;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [self pp_openReminder:[self pp_reminderAtIndexPath:indexPath]];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath API_AVAILABLE(ios(11.0)) {
    PPPetReminder *rem = [self pp_reminderAtIndexPath:indexPath];
    if (!rem || [self.pendingToggles containsObject:rem.reminderID]) return nil;

    __weak typeof(self) ws = self;
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                     title:kLang(@"Delete") ?: @"Delete"
                                                                   handler:^(__unused UIContextualAction *a, __unused UIView *sv, void (^ch)(BOOL)) {
        [ws pp_deleteReminderAtIndex:[ws pp_indexForReminder:rem]];
        ch(YES);
    }];
    del.image = [UIImage systemImageNamed:@"trash.fill"];
    return [UISwipeActionsConfiguration configurationWithActions:@[del]];
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)tableView
    contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath
                                       point:(CGPoint)point API_AVAILABLE(ios(13.0)) {
    PPPetReminder *rem = [self pp_reminderAtIndexPath:indexPath];
    if (!rem || [self.pendingToggles containsObject:rem.reminderID]) return nil;

    __weak typeof(self) ws = self;

    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil
        actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        UIAction *editAct = [UIAction actionWithTitle:kLang(@"Edit") ?: @"Edit"
                                                image:[UIImage systemImageNamed:@"pencil.circle"]
                                           identifier:nil handler:^(__unused UIAction *a) {
            [ws pp_openReminder:rem];
        }];
        NSString *togTitle = rem.enabled ? (kLang(@"pet_reminder_disable") ?: @"Disable")
                                         : (kLang(@"pet_reminder_enable")  ?: @"Enable");
        UIAction *togAct = [UIAction actionWithTitle:togTitle
                                               image:[UIImage systemImageNamed:rem.enabled ? @"bell.slash" : @"bell.badge"]
                                          identifier:nil handler:^(__unused UIAction *a) {
            [ws pp_toggleReminderAtIndex:[ws pp_indexForReminder:rem] enabled:!rem.enabled];
        }];
        UIAction *delAct = [UIAction actionWithTitle:kLang(@"Delete") ?: @"Delete"
                                               image:[UIImage systemImageNamed:@"trash.circle"]
                                          identifier:nil handler:^(__unused UIAction *a) {
            [ws pp_deleteReminderAtIndex:[ws pp_indexForReminder:rem]];
        }];
        delAct.attributes = UIMenuElementAttributesDestructive;
        return [UIMenu menuWithTitle:@"" children:@[editAct, togAct, delAct]];
    }];
}

#pragma mark - Dark Mode

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (![self.traitCollection.preferredContentSizeCategory isEqualToString:previousTraitCollection.preferredContentSizeCategory]) {
        [self pp_updateSummaryAxis];
        [self pp_updateSummaryHeaderLayout];
        if (self.usesInboxTags) {
            [self.tableView reloadData];
            [self pp_layoutTemplates];
        } else {
            [self.tableView beginUpdates];
            [self.tableView endUpdates];
        }
    }
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
        [self pp_applyCanvasBackground];
        if (self.usesInboxTags) {
            [self pp_refreshPetFilter];
            [self.tableView reloadData];
        }
    }
}

@end
