//
//  PPHomeLocationSheetViewController.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 4/11/26.
//

#import "PPHomeLocationSheetViewController.h"
#import <math.h>


@implementation PPHomeLocationActionCard {
    UIView *_surfaceView;
    UIView *_iconChipView;
    UIImageView *_iconView;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    UIImageView *_chevronView;
    UIColor *_currentTintColor;
    BOOL _showsChevron;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) {
        return nil;
    }

    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = NO;
    self.layer.shadowOpacity = 0.0f;
    self.layer.shadowRadius = 18.0f;
    self.layer.shadowOffset = CGSizeMake(0.0, 12.0);
    [self pp_setShadowColor:[UIColor colorWithWhite:0.03 alpha:1.0]];

    _surfaceView = [[UIView alloc] init];
    _surfaceView.translatesAutoresizingMaskIntoConstraints = NO;
    _surfaceView.userInteractionEnabled = NO;
    _surfaceView.layer.cornerRadius = 16.0;
    _surfaceView.layer.cornerCurve = kCACornerCurveContinuous;
    _surfaceView.layer.borderWidth = 1.0;
    _surfaceView.clipsToBounds = YES;
    [self addSubview:_surfaceView];



    _iconChipView = [[UIView alloc] init];
    _iconChipView.translatesAutoresizingMaskIntoConstraints = NO;
    _iconChipView.userInteractionEnabled = NO;
    _iconChipView.layer.cornerRadius = 12.0;
    _iconChipView.layer.cornerCurve = kCACornerCurveContinuous;
    [_surfaceView addSubview:_iconChipView];

    _iconView = [[UIImageView alloc] init];
    _iconView.translatesAutoresizingMaskIntoConstraints = NO;
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    [_iconChipView addSubview:_iconView];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    UIFont *titleFont =
        [GM boldFontWithSize:16] ?:
            [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
    _titleLabel.font =
        [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline]
            scaledFontForFont:titleFont];
    _titleLabel.adjustsFontForContentSizeCategory = YES;
    _titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    _titleLabel.textColor = AppPrimaryTextClr ?: UIColor.labelColor;
    _titleLabel.numberOfLines = 0;
    _titleLabel.lineBreakMode = NSLineBreakByWordWrapping;
    [_surfaceView addSubview:_titleLabel];

    _subtitleLabel = [[UILabel alloc] init];
    _subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    UIFont *subtitleFont =
        [GM MidFontWithSize:12] ?:
            [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    _subtitleLabel.font =
        [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
            scaledFontForFont:subtitleFont];
    _subtitleLabel.adjustsFontForContentSizeCategory = YES;
    _subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    _subtitleLabel.textColor = [AppPrimaryTextClr colorWithAlphaComponent:0.64] ?: UIColor.secondaryLabelColor;
    _subtitleLabel.numberOfLines = 0;
    _subtitleLabel.lineBreakMode = NSLineBreakByWordWrapping;
    [_surfaceView addSubview:_subtitleLabel];

    UIImage *chevronImage =
        [UIImage pp_symbolNamed:(Language.isRTL ? @"chevron.left" : @"chevron.right")
                      pointSize:12
                         weight:UIImageSymbolWeightBold
                          scale:UIImageSymbolScaleSmall
                        palette:@[[AppPrimaryTextClr colorWithAlphaComponent:0.46] ?: UIColor.secondaryLabelColor]
                   makeTemplate:YES];
    _chevronView = [[UIImageView alloc] initWithImage:chevronImage];
    _chevronView.translatesAutoresizingMaskIntoConstraints = NO;
    _chevronView.contentMode = UIViewContentModeScaleAspectFit;
    [_surfaceView addSubview:_chevronView];

    UIStackView *textStack = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _subtitleLabel]];
    textStack.axis = UILayoutConstraintAxisVertical;
    textStack.spacing = 2.0;
    textStack.alignment = UIStackViewAlignmentFill;

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_iconChipView, textStack, _chevronView]];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 12.0;
    row.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [_surfaceView addSubview:row];
    [_iconChipView setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_chevronView setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    NSLayoutConstraint *chevronWidth = [_chevronView.widthAnchor constraintEqualToConstant:12.0];
    chevronWidth.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[
        [_surfaceView.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_surfaceView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_surfaceView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_surfaceView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [row.leadingAnchor constraintEqualToAnchor:_surfaceView.leadingAnchor constant:14.0],
        [row.trailingAnchor constraintEqualToAnchor:_surfaceView.trailingAnchor constant:-14.0],
        [row.topAnchor constraintEqualToAnchor:_surfaceView.topAnchor constant:11.0],
        [row.bottomAnchor constraintEqualToAnchor:_surfaceView.bottomAnchor constant:-11.0],
        [_iconChipView.widthAnchor constraintEqualToConstant:40.0],
        [_iconChipView.heightAnchor constraintEqualToConstant:40.0],
        [_iconView.centerXAnchor constraintEqualToAnchor:_iconChipView.centerXAnchor],
        [_iconView.centerYAnchor constraintEqualToAnchor:_iconChipView.centerYAnchor],
        [_iconView.widthAnchor constraintEqualToConstant:19.0],
        [_iconView.heightAnchor constraintEqualToConstant:19.0],
        chevronWidth,
        [_chevronView.heightAnchor constraintEqualToConstant:12.0],
        [self.heightAnchor constraintGreaterThanOrEqualToConstant:64.0]
    ]];

    [self addTarget:self action:@selector(pp_touchDown) forControlEvents:UIControlEventTouchDown];
    [self addTarget:self action:@selector(pp_touchUp) forControlEvents:UIControlEventTouchUpInside];
    [self addTarget:self action:@selector(pp_touchUp) forControlEvents:UIControlEventTouchUpOutside];
    [self addTarget:self action:@selector(pp_touchUp) forControlEvents:UIControlEventTouchCancel];

    return self;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:_surfaceView.layer.cornerRadius].CGPath;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    [self pp_applyVisualState];
}

- (void)configureWithTitle:(NSString *)title
                  subtitle:(nullable NSString *)subtitle
                  iconName:(nullable NSString *)iconName
                 tintColor:(UIColor *)tintColor
               showsChevron:(BOOL)showsChevron
{
    UIColor *resolvedTint = tintColor ?: (AppPrimaryClr ?: UIColor.systemPinkColor);
    _currentTintColor = resolvedTint;
    _showsChevron = showsChevron;
    _titleLabel.text = PPSafeString(title);
    _subtitleLabel.text = PPSafeString(subtitle);
    _subtitleLabel.hidden = (PPSafeString(subtitle).length == 0);
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = PPSafeString(title);
    self.accessibilityHint = PPSafeString(subtitle);
    self.accessibilityTraits =
        showsChevron ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText;
    _surfaceView.accessibilityElementsHidden = YES;
    _chevronView.hidden = !showsChevron;
    self.userInteractionEnabled = showsChevron;
    _iconView.image =
        [UIImage pp_symbolNamed:PPSafeString(iconName)
                      pointSize:17
                         weight:UIImageSymbolWeightSemibold
                          scale:UIImageSymbolScaleMedium
                        palette:@[resolvedTint]
                   makeTemplate:YES];
    [self pp_applyVisualState];
}

- (void)pp_applyVisualState
{
    UIColor *resolvedTint = _currentTintColor ?: (AppPrimaryClr ?: UIColor.systemPinkColor);
    _surfaceView.backgroundColor = _showsChevron
        ? UIColor.clearColor
        : [resolvedTint colorWithAlphaComponent:0.055];
    _surfaceView.layer.borderWidth = _showsChevron ? 0.0 : 1.0;
    [_surfaceView pp_setBorderColor:_showsChevron
        ? UIColor.clearColor
        : [resolvedTint colorWithAlphaComponent:0.20]];
    _iconChipView.backgroundColor = [resolvedTint colorWithAlphaComponent:0.10];
    _iconChipView.layer.borderWidth = 0.0;
    _titleLabel.textColor = AppPrimaryTextClr;
    _subtitleLabel.textColor = AppSecondaryTextClr;
    _iconView.tintColor = resolvedTint;
    _chevronView.tintColor = AppSecondaryTextClr;
}

- (void)pp_touchDown
{
    if (!_showsChevron || UIAccessibilityIsReduceMotionEnabled()) {
        return;
    }

    [UIView animateWithDuration:0.12
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.transform = CGAffineTransformMakeScale(0.98, 0.98);
        self.alpha = 0.97;
    } completion:nil];
}

- (void)pp_touchUp
{
    if (!_showsChevron || UIAccessibilityIsReduceMotionEnabled()) {
        self.transform = CGAffineTransformIdentity;
        self.alpha = 1.0;
        return;
    }

    [UIView animateWithDuration:0.24
                          delay:0.0
         usingSpringWithDamping:0.80
          initialSpringVelocity:0.30
                        options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.transform = CGAffineTransformIdentity;
        self.alpha = 1.0;
    } completion:nil];
}

@end





@implementation PPHomeLocationSheetViewController {
    UIScrollView *_scrollView;
    UIStackView *_contentStack;
    UIStackView *_recentStack;
    UIStackView *_choiceStack;
    UIView *_choiceSurface;
    UIView *_recentSurface;
    UIStackView *_header;
    PPHomeLocationActionCard *_currentCard;
    PPHomeLocationActionCard *_useCurrentCard;
    PPHomeLocationActionCard *_changeAreaCard;
    PPHomeLocationActionCard *_settingsCard;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    UILabel *_recentTitleLabel;
    UILabel *_currentTitleLabel;
    UILabel *_choicesTitleLabel;
    UIButton *_backButton;
    CGFloat _preferredDetentHeight;
    BOOL _dismissingAction;
}

- (void)pp_presentFrom:(UIViewController *)presenter completion:(void (^)(void))completion
{
    self.modalPresentationStyle = UIModalPresentationPageSheet;
    _preferredDetentHeight = 400.0;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = self.sheetPresentationController;
        if (@available(iOS 16.0, *)) {
            __weak typeof(self) weakSelf = self;
            sheet.detents = @[
                [UISheetPresentationControllerDetent customDetentWithIdentifier:@"pp.location.content"
                    resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> context) {
                        __strong typeof(weakSelf) self = weakSelf;
                        CGFloat desired = self ? self->_preferredDetentHeight : 400.0;
                        return MIN(MAX(280.0, desired), context.maximumDetentValue * 0.9);
                    }],
                UISheetPresentationControllerDetent.largeDetent
            ];
            sheet.selectedDetentIdentifier = @"pp.location.content";
        } else {
            sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent,
                              UISheetPresentationControllerDetent.largeDetent];
            sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierMedium;
        }
        sheet.prefersGrabberVisible = YES;
        sheet.prefersScrollingExpandsWhenScrolledToEdge = YES;
        sheet.preferredCornerRadius = 28.0;
    }
    [presenter presentViewController:self animated:YES completion:completion];
}

- (UILabel *)pp_labelWithSize:(CGFloat)size bold:(BOOL)bold style:(UIFontTextStyle)style
{
    UILabel *label = [[UILabel alloc] init];
    UIFont *font = bold ? [GM boldFontWithSize:size] : [GM MidFontWithSize:size];
    label.font = [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:
                  font ?: [UIFont systemFontOfSize:size weight:bold ? UIFontWeightSemibold : UIFontWeightRegular]];
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = 0;
    label.textAlignment = Language.alignmentForCurrentLanguage;
    label.textColor = bold ? AppPrimaryTextClr : AppSecondaryTextClr;
    return label;
}

- (UIView *)pp_groupForStack:(UIStackView *)stack
{
    UIView *surface = [[UIView alloc] init];
    surface.backgroundColor = [GM AppForegroundColor];
    surface.layer.cornerRadius = 20.0;
    surface.layer.cornerCurve = kCACornerCurveContinuous;
    surface.layer.borderWidth = 1.0;
    [surface pp_setBorderColor:[UIColor ppSurfaceBorder]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [surface addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:surface.leadingAnchor constant:3.0],
        [stack.trailingAnchor constraintEqualToAnchor:surface.trailingAnchor constant:-3.0],
        [stack.topAnchor constraintEqualToAnchor:surface.topAnchor constant:3.0],
        [stack.bottomAnchor constraintEqualToAnchor:surface.bottomAnchor constant:-3.0]
    ]];
    return surface;
}

- (void)pp_appendDividerToStack:(UIStackView *)stack
{
    UIView *host = [[UIView alloc] init];
    host.translatesAutoresizingMaskIntoConstraints = NO;
    host.userInteractionEnabled = NO;
    host.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    UIView *line = [[UIView alloc] init];
    line.translatesAutoresizingMaskIntoConstraints = NO;
    line.backgroundColor = [UIColor.ppSurfaceBorder colorWithAlphaComponent:0.82];
    line.userInteractionEnabled = NO;
    [host addSubview:line];
    CGFloat pixel = 1.0 / MAX(UIScreen.mainScreen.scale, 1.0);
    [NSLayoutConstraint activateConstraints:@[
        [host.heightAnchor constraintEqualToConstant:pixel],
        [line.leadingAnchor constraintEqualToAnchor:host.leadingAnchor constant:54.0],
        [line.trailingAnchor constraintEqualToAnchor:host.trailingAnchor constant:-14.0],
        [line.topAnchor constraintEqualToAnchor:host.topAnchor],
        [line.bottomAnchor constraintEqualToAnchor:host.bottomAnchor]
    ]];
    [stack addArrangedSubview:host];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = AppBackgroundClr;
    self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [self pp_buildUI];
    [self pp_reloadContent];
}

- (void)pp_buildUI
{
    _titleLabel = [self pp_labelWithSize:24 bold:YES style:UIFontTextStyleTitle2];
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _backButton = [self pp_ButtonWithSystemName:@"xmark" action:@selector(pp_handleBack)];
    _backButton.accessibilityLabel = kLang(@"Close") ?: @"Close";
    _backButton.backgroundColor = [GM AppForegroundColor];
    _backButton.tintColor = AppPrimaryTextClr;
    _header = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _backButton]];
    _header.translatesAutoresizingMaskIntoConstraints = NO;
    _header.axis = UILayoutConstraintAxisHorizontal;
    _header.alignment = UIStackViewAlignmentCenter;
    _header.spacing = 12.0;
    _header.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [self.view addSubview:_header];

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _scrollView.showsVerticalScrollIndicator = YES;
    [self.view addSubview:_scrollView];
    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.spacing = 10.0;
    _contentStack.alignment = UIStackViewAlignmentFill;
    [_scrollView addSubview:_contentStack];

    _subtitleLabel = [self pp_labelWithSize:14 bold:NO style:UIFontTextStyleSubheadline];
    _currentTitleLabel = [self pp_labelWithSize:13 bold:YES style:UIFontTextStyleCaption1];
    _currentTitleLabel.text = kLang(@"home_location_sheet_active_area") ?: @"Browsing around";
    _currentTitleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _choicesTitleLabel = [self pp_labelWithSize:13 bold:YES style:UIFontTextStyleCaption1];
    _choicesTitleLabel.text = kLang(@"home_location_sheet_methods") ?: @"Change browsing area";
    _choicesTitleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _currentCard = [[PPHomeLocationActionCard alloc] init];
    _useCurrentCard = [[PPHomeLocationActionCard alloc] init];
    _changeAreaCard = [[PPHomeLocationActionCard alloc] init];
    _settingsCard = [[PPHomeLocationActionCard alloc] init];
    [_useCurrentCard addTarget:self action:@selector(pp_handleUseCurrentLocation) forControlEvents:UIControlEventTouchUpInside];
    [_changeAreaCard addTarget:self action:@selector(pp_handleChangeArea) forControlEvents:UIControlEventTouchUpInside];
    [_settingsCard addTarget:self action:@selector(pp_handleOpenSettings) forControlEvents:UIControlEventTouchUpInside];
    _choiceStack = [[UIStackView alloc] init];
    _choiceStack.axis = UILayoutConstraintAxisVertical;
    _choiceStack.spacing = 0;
    _choiceSurface = [self pp_groupForStack:_choiceStack];

    _recentTitleLabel = [self pp_labelWithSize:13 bold:YES style:UIFontTextStyleCaption1];
    _recentTitleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _recentStack = [[UIStackView alloc] init];
    _recentStack.axis = UILayoutConstraintAxisVertical;
    _recentStack.spacing = 0;
    _recentSurface = [self pp_groupForStack:_recentStack];

    for (UIView *section in @[_subtitleLabel, _currentTitleLabel, _currentCard,
                              _choicesTitleLabel, _choiceSurface, _recentTitleLabel, _recentSurface]) {
        [_contentStack addArrangedSubview:section];
    }
    [_contentStack setCustomSpacing:5.0 afterView:_currentTitleLabel];
    [_contentStack setCustomSpacing:5.0 afterView:_choicesTitleLabel];
    [_contentStack setCustomSpacing:5.0 afterView:_recentTitleLabel];
    [_contentStack setCustomSpacing:16.0 afterView:_currentCard];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_header.topAnchor constraintEqualToAnchor:safe.topAnchor constant:14.0],
        [_header.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:18.0],
        [_header.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-18.0],
        [_backButton.widthAnchor constraintEqualToConstant:44.0],
        [_backButton.heightAnchor constraintEqualToConstant:44.0],
        [_scrollView.topAnchor constraintEqualToAnchor:_header.bottomAnchor constant:4.0],
        [_scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor],
        [_contentStack.leadingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:18.0],
        [_contentStack.trailingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-18.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-16.0],
        [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-36.0]
    ]];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    CGFloat width = CGRectGetWidth(_contentStack.bounds);
    if (width <= 0.0) return;
    CGSize fitting = [_contentStack systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
        withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat desired = ceil(CGRectGetHeight(_header.bounds) + fitting.height + 34.0);
    if (fabs(_preferredDetentHeight - desired) > 2.0) {
        _preferredDetentHeight = desired;
        if (@available(iOS 16.0, *)) {
            [self.sheetPresentationController invalidateDetents];
        }
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    if (!self.isViewLoaded) return;
    self.view.backgroundColor = AppBackgroundClr;
    [_choiceSurface pp_setBorderColor:[UIColor ppSurfaceBorder]];
    [_recentSurface pp_setBorderColor:[UIColor ppSurfaceBorder]];
    [self.view setNeedsLayout];
}

- (void)pp_reloadContent
{
    _titleLabel.text = PPSafeString(self.sheetTitleText);
    _subtitleLabel.text = PPSafeString(self.sheetSubtitleText);

    [_currentCard configureWithTitle:(self.currentLocationTitle.length > 0 ? self.currentLocationTitle : (kLang(@"Select your location") ?: @"Select your location"))
                            subtitle:PPSafeString(self.currentLocationSubtitle)
                            iconName:@"location.fill"
                           tintColor:(AppPrimaryClr ?: UIColor.systemPinkColor)
                         showsChevron:NO];
    _currentCard.accessibilityIdentifier = @"home.location.currentArea";

    [_useCurrentCard configureWithTitle:(kLang(@"home_location_sheet_use_current") ?: @"Use current location")
                               subtitle:(kLang(@"home_location_sheet_use_current_subtitle") ?: @"Refresh nearby pets and services using GPS")
                               iconName:@"location.north.fill"
                              tintColor:UIColor.systemBlueColor
                            showsChevron:YES];

    [_changeAreaCard configureWithTitle:(kLang(@"home_location_sheet_change_area") ?: @"Change area")
                               subtitle:(kLang(@"home_location_sheet_change_area_subtitle") ?: @"Pick another city or neighborhood")
                               iconName:@"map.fill"
                              tintColor:UIColor.systemOrangeColor
                            showsChevron:YES];

    [_settingsCard configureWithTitle:(kLang(@"Open Settings") ?: @"Open Settings")
                             subtitle:(kLang(@"home_location_sheet_open_settings_subtitle") ?: @"Allow location access to keep nearby results accurate")
                             iconName:@"gearshape.fill"
                            tintColor:UIColor.systemIndigoColor
                          showsChevron:YES];
    _useCurrentCard.accessibilityIdentifier = @"home.location.useCurrent";

    _settingsCard.accessibilityIdentifier = @"home.location.openSettings";
    _changeAreaCard.accessibilityIdentifier = @"home.location.changeArea";
    _useCurrentCard.hidden = !self.showsUseCurrentLocationAction;
    _settingsCard.hidden = !self.showsOpenSettingsAction;

    // Rebuild only the visible choices so separators never remain beside a
    // hidden permission action.
    for (UIView *view in _choiceStack.arrangedSubviews.copy) {
        [_choiceStack removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    NSMutableArray<UIView *> *visibleChoices = [NSMutableArray array];
    if (!_useCurrentCard.hidden) [visibleChoices addObject:_useCurrentCard];
    if (!_settingsCard.hidden) [visibleChoices addObject:_settingsCard];
    [visibleChoices addObject:_changeAreaCard];
    [visibleChoices enumerateObjectsUsingBlock:^(UIView *view, NSUInteger index, __unused BOOL *stop) {
        if (index > 0) [self pp_appendDividerToStack:_choiceStack];
        [_choiceStack addArrangedSubview:view];
    }];

    _recentTitleLabel.text = kLang(@"home_location_sheet_recent_title") ?: @"Recent locations";
    _recentTitleLabel.hidden = (self.recentLocations.count == 0);

    for (UIView *subview in _recentStack.arrangedSubviews.copy) {
        [_recentStack removeArrangedSubview:subview];
        [subview removeFromSuperview];
    }

    NSInteger index = 0;
    for (NSDictionary *record in self.recentLocations ?: @[]) {
        PPHomeLocationActionCard *card = [[PPHomeLocationActionCard alloc] init];
        card.tag = index;
        NSString *title = PPSafeString(record[@"title"]);
        NSString *subtitle = PPSafeString(record[@"subtitle"]);
        if (subtitle.length == 0) {
            subtitle = kLang(@"home_location_sheet_recent_subtitle") ?: @"Tap to reuse this location";
        }
        [card configureWithTitle:title
                        subtitle:subtitle
                        iconName:@"clock.arrow.circlepath"
                       tintColor:[UIColor colorWithRed:0.18 green:0.61 blue:0.58 alpha:1.0]
                     showsChevron:YES];
        card.accessibilityIdentifier = [NSString stringWithFormat:@"home.location.recent.%ld", (long)index];
        [card addTarget:self action:@selector(pp_handleRecentLocationTap:) forControlEvents:UIControlEventTouchUpInside];
        if (index > 0) [self pp_appendDividerToStack:_recentStack];
        [_recentStack addArrangedSubview:card];
        index += 1;
    }
    _recentSurface.hidden = (self.recentLocations.count == 0);
}

- (void)pp_handleUseCurrentLocation
{
    [self pp_dismissThenRun:self.onUseCurrentLocation];
}

- (void)pp_handleChangeArea
{
    [self pp_dismissThenRun:self.onChangeArea];
}

- (void)pp_handleOpenSettings
{
    [self pp_dismissThenRun:self.onOpenSettings];
}

- (void)pp_handleRecentLocationTap:(PPHomeLocationActionCard *)sender
{
    NSInteger index = sender.tag;
    if (index < 0 || index >= (NSInteger)self.recentLocations.count) {
        return;
    }

    NSDictionary *record = self.recentLocations[(NSUInteger)index];
    void (^selectBlock)(void) = ^{
        if (self.onSelectRecentLocation) {
            self.onSelectRecentLocation(record);
        }
    };
    [self pp_dismissThenRun:selectBlock];
}

- (void)pp_handleBack
{
    [self pp_dismissThenRun:nil];
}

- (void)pp_dismissThenRun:(dispatch_block_t)block
{
    if (_dismissingAction) return;
    _dismissingAction = YES;
    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:block];
    } else if (block) {
        block();
    }
}

@end
