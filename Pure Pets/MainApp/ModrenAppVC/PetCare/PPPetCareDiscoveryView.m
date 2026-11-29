#import "PPPetCareDiscoveryView.h"
#import "PetCareHelpers.h"
#import "PPDesignTokens.h"
#import "AppClasses.h"

static UIFont *PPCareFont(CGFloat size, UIFontTextStyle style, BOOL emphasized, UITraitCollection *traits)
{
    UIFont *font = emphasized ? [GM boldFontWithSize:size] : [GM MidFontWithSize:size];
    return [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:font compatibleWithTraitCollection:traits];
}

static UILabel *PPCareLabel(void)
{
    UILabel *label = [[UILabel alloc] init];
    label.numberOfLines = 0;
    label.adjustsFontForContentSizeCategory = YES;
    label.textAlignment = [Language alignmentForCurrentLanguage];
    [label setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh + 1 forAxis:UILayoutConstraintAxisVertical];
    return label;
}

static UIButton *PPCareButton(NSString *identifier)
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.accessibilityIdentifier = identifier;
    button.titleLabel.numberOfLines = 0;
    NSLayoutConstraint *height = [button.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin];
    NSLayoutConstraint *width = [button.widthAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin];
    height.priority = width.priority = 999; // UIStackView may hide an action while loading.
    [NSLayoutConstraint activateConstraints:@[height, width]];
    return button;
}

static UIImageView *PPCareAttachDisclosureChevron(UIButton *button)
{
    UIImageSymbolConfiguration *symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:11.0
                                                                                               weight:UIImageSymbolWeightSemibold
                                                                                                scale:UIImageSymbolScaleSmall];
    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.down" withConfiguration:symbolConfig]];
    chevron.translatesAutoresizingMaskIntoConstraints = NO;
    chevron.contentMode = UIViewContentModeScaleAspectFit;
    chevron.userInteractionEnabled = NO;
    chevron.isAccessibilityElement = NO;
    [button addSubview:chevron];
    [NSLayoutConstraint activateConstraints:@[
        [chevron.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-12.0],
        [chevron.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [chevron.widthAnchor constraintLessThanOrEqualToConstant:12.0],
        [chevron.heightAnchor constraintLessThanOrEqualToConstant:12.0]
    ]];
    return chevron;
}

@implementation PPPetCareDiscoveryView {
    UIStackView *_stack;
    NSLayoutConstraint *_contentWidthConstraint;
    UIStackView *_modeStack;
    UIView *_finderConsoleSurface;
    UIStackView *_finderStack;
    UIView *_consoleDivider;
    UIStackView *_scopeStack;
    UIStackView *_resultStack;
    UIStackView *_resultCluster;
    UIView *_resultDot;
    UIStackView *_resultActionsStack;
    UIImageView *_kindChevron;
    UIImageView *_filterChevron;
    BOOL _searchFocused;
    UILabel *_title;
    UILabel *_subtitle;
    UILabel *_resultLabel;
    UILabel *_retainedLabel;
    UIView *_searchSurface;
    UIImageView *_searchIcon;
    UIView *_careContainer;
    UIImageView *_careMark;
    LOTAnimationView *_careLottieView;
    BOOL _careLottieLoaded;
    NSDictionary *_rawCareLottieJSON;
    UIUserInterfaceStyle _lastCareLottieStyle;
    UIView *_stateSurface;
    UIStackView *_stateStack;
    UIImageView *_stateIcon;
    UILabel *_stateTitle;
    UILabel *_stateMessage;
    UIActivityIndicatorView *_activity;
    UIView *_selectionLine;
    UIView *_modeSeparator;
    NSLayoutConstraint *_selectionCenter;
    NSLayoutConstraint *_selectionWidth;
    PPPetCareInitialSection _selectedSection;
    BOOL _hasConfiguration;
    BOOL _loading;
    PPPetCareDiscoveryState _state;
    NSString *_kindName;
    NSString *_filterName;
    NSUInteger _count;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.accessibilityIdentifier = @"petCare.discovery";
    _stack = [[UIStackView alloc] init];
    _stack.translatesAutoresizingMaskIntoConstraints = NO;
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.alignment = UIStackViewAlignmentFill;
    _stack.spacing = PPSpaceBase;
    [self addSubview:_stack];

    // Width is a required input, never an intrinsic-size preference. Activate
    // only after a real viewport is available (the controller starts at CGRectZero).
    _contentWidthConstraint = [_stack.widthAnchor constraintEqualToConstant:0];
    _contentWidthConstraint.priority = UILayoutPriorityRequired;
    [NSLayoutConstraint activateConstraints:@[
        [_stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:PPSpaceBase],
        [_stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-PPSpaceSM],
        [_stack.centerXAnchor constraintEqualToAnchor:self.centerXAnchor]
    ]];
    [self pp_updateContentWidthForWidth:CGRectGetWidth(frame)];

    _title = PPCareLabel();
    _title.accessibilityTraits = UIAccessibilityTraitHeader;
    _subtitle = PPCareLabel();
    UIStackView *introCopy = [[UIStackView alloc] initWithArrangedSubviews:@[_title, _subtitle]];
    introCopy.axis = UILayoutConstraintAxisVertical;
    introCopy.spacing = PPSpaceXS;
    _careContainer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 124.0, 62.0)];
    _careContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _careContainer.backgroundColor = UIColor.clearColor;
    _careContainer.clipsToBounds = NO;
    _careContainer.isAccessibilityElement = NO;
    NSLayoutConstraint *markWidth = [_careContainer.widthAnchor constraintEqualToConstant:124.0];
    markWidth.priority = 999;
    markWidth.active = YES;
    NSLayoutConstraint *markHeight = [_careContainer.heightAnchor constraintEqualToConstant:62.0];
    markHeight.priority = 999;
    markHeight.active = YES;
    [_careContainer setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_careContainer setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    _careMark = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"cross.case"]];
    _careMark.translatesAutoresizingMaskIntoConstraints = NO;
    _careMark.contentMode = UIViewContentModeScaleAspectFit;
    _careMark.isAccessibilityElement = NO;
    _careMark.tintColor = PPPetCareDarkAccentColor();
    [_careContainer addSubview:_careMark];

    _careLottieView = [[LOTAnimationView alloc] initWithFrame:CGRectMake(0, 0, 124.0, 62.0)];
    _careLottieView.translatesAutoresizingMaskIntoConstraints = NO;
    _careLottieView.contentMode = UIViewContentModeScaleAspectFit;
    _careLottieView.backgroundColor = UIColor.clearColor;
    _careLottieView.opaque = NO;
    _careLottieView.loopAnimation = YES;
    _careLottieView.animationSpeed = 0.5;
    _careLottieView.isAccessibilityElement = NO;
    _careLottieView.alpha = 0.0;
    _careLottieView.hidden = YES;
    [_careContainer addSubview:_careLottieView];

    [NSLayoutConstraint activateConstraints:@[
        [_careMark.centerXAnchor constraintEqualToAnchor:_careContainer.centerXAnchor],
        [_careMark.centerYAnchor constraintEqualToAnchor:_careContainer.centerYAnchor],
        [_careMark.widthAnchor constraintEqualToConstant:38.0],
        [_careMark.heightAnchor constraintEqualToConstant:38.0],

        [_careLottieView.leadingAnchor constraintEqualToAnchor:_careContainer.leadingAnchor],
        [_careLottieView.trailingAnchor constraintEqualToAnchor:_careContainer.trailingAnchor],
        [_careLottieView.topAnchor constraintEqualToAnchor:_careContainer.topAnchor],
        [_careLottieView.bottomAnchor constraintEqualToAnchor:_careContainer.bottomAnchor]
    ]];

    UIStackView *intro = [[UIStackView alloc] initWithArrangedSubviews:@[introCopy, _careContainer]];
    intro.alignment = UIStackViewAlignmentTop;
    intro.spacing = PPSpaceBase;
    [_stack addArrangedSubview:intro];

    [self pp_loadCareLottieAnimation];

    _medicineButton = PPCareButton(@"petCare.medicines");
    _vetsButton = PPCareButton(@"petCare.veterinarians");
    _clinicsButton = PPCareButton(@"petCare.clinics");
    _medicineButton.tag = PPPetCareInitialSectionMedicines;
    _vetsButton.tag = PPPetCareInitialSectionVeterinarians;
    _clinicsButton.tag = PPPetCareInitialSectionClinics;
    UIView *modeSurface = [[UIView alloc] init];
    _modeStack = [[UIStackView alloc] initWithArrangedSubviews:@[_medicineButton, _vetsButton, _clinicsButton]];
    _modeStack.translatesAutoresizingMaskIntoConstraints = NO;
    _modeStack.distribution = UIStackViewDistributionFillEqually;
    _modeStack.spacing = PPSpaceSM;
    [modeSurface addSubview:_modeStack];
    _modeSeparator = [[UIView alloc] init];
    _modeSeparator.translatesAutoresizingMaskIntoConstraints = NO;
    [modeSurface addSubview:_modeSeparator];
    _selectionLine = [[UIView alloc] init];
    _selectionLine.translatesAutoresizingMaskIntoConstraints = NO;
    _selectionLine.layer.cornerRadius = 1.5;
    _selectionLine.isAccessibilityElement = NO;
    [modeSurface addSubview:_selectionLine];
    [NSLayoutConstraint activateConstraints:@[
        [_modeStack.topAnchor constraintEqualToAnchor:modeSurface.topAnchor],
        [_modeStack.leadingAnchor constraintEqualToAnchor:modeSurface.leadingAnchor],
        [_modeStack.trailingAnchor constraintEqualToAnchor:modeSurface.trailingAnchor],
        [_modeStack.bottomAnchor constraintEqualToAnchor:modeSurface.bottomAnchor constant:-PPSpaceSM],
        [_modeSeparator.leadingAnchor constraintEqualToAnchor:modeSurface.leadingAnchor],
        [_modeSeparator.trailingAnchor constraintEqualToAnchor:modeSurface.trailingAnchor],
        [_modeSeparator.bottomAnchor constraintEqualToAnchor:modeSurface.bottomAnchor],
        [_modeSeparator.heightAnchor constraintEqualToConstant:0.5],
        [_selectionLine.bottomAnchor constraintEqualToAnchor:modeSurface.bottomAnchor],
        [_selectionLine.heightAnchor constraintEqualToConstant:3]
    ]];
    [_stack addArrangedSubview:modeSurface];

    _finderConsoleSurface = [[UIView alloc] init];
    _finderConsoleSurface.translatesAutoresizingMaskIntoConstraints = NO;
    _finderConsoleSurface.accessibilityIdentifier = @"petCare.finderConsole";
    PPApplyContinuousCorners(_finderConsoleSurface, PPCornerCard);
    _finderConsoleSurface.layer.masksToBounds = NO;
    _finderConsoleSurface.clipsToBounds = NO;

    _finderStack = [[UIStackView alloc] init];
    _finderStack.translatesAutoresizingMaskIntoConstraints = NO;
    _finderStack.axis = UILayoutConstraintAxisVertical;
    _finderStack.spacing = 10.0;
    [_finderConsoleSurface addSubview:_finderStack];
    [NSLayoutConstraint activateConstraints:@[
        [_finderStack.topAnchor constraintEqualToAnchor:_finderConsoleSurface.topAnchor constant:PPSpaceMD],
        [_finderStack.leadingAnchor constraintEqualToAnchor:_finderConsoleSurface.leadingAnchor constant:PPSpaceMD],
        [_finderStack.trailingAnchor constraintEqualToAnchor:_finderConsoleSurface.trailingAnchor constant:-PPSpaceMD],
        [_finderStack.bottomAnchor constraintEqualToAnchor:_finderConsoleSurface.bottomAnchor constant:-10.0]
    ]];

    _searchSurface = [[UIView alloc] init];
    PPApplyContinuousCorners(_searchSurface, 14.0);
    _searchField = [[UITextField alloc] init];
    _searchField.translatesAutoresizingMaskIntoConstraints = NO;
    _searchField.adjustsFontForContentSizeCategory = YES;
    _searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    _searchField.returnKeyType = UIReturnKeySearch;
    _searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    _searchField.accessibilityIdentifier = @"petCare.search";
    _searchField.inputAssistantItem.leadingBarButtonGroups = @[];
    _searchField.inputAssistantItem.trailingBarButtonGroups = @[];
    [_searchField addTarget:self action:@selector(pp_searchEditingDidBegin) forControlEvents:UIControlEventEditingDidBegin];
    [_searchField addTarget:self action:@selector(pp_searchEditingDidEnd) forControlEvents:UIControlEventEditingDidEnd];
    [_searchField addTarget:self action:@selector(pp_searchTextVisualChanged) forControlEvents:UIControlEventEditingChanged];

    UIImageSymbolConfiguration *searchIconCfg = [UIImageSymbolConfiguration configurationWithPointSize:17.0
                                                                                              weight:UIImageSymbolWeightSemibold
                                                                                               scale:UIImageSymbolScaleMedium];
    _searchIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass" withConfiguration:searchIconCfg]];
    _searchIcon.translatesAutoresizingMaskIntoConstraints = NO;
    _searchIcon.contentMode = UIViewContentModeScaleAspectFit;
    _searchIcon.isAccessibilityElement = NO;
    _searchIcon.adjustsImageSizeForAccessibilityContentSizeCategory = YES;
    [_searchSurface addSubview:_searchIcon];
    [_searchSurface addSubview:_searchField];
    [NSLayoutConstraint activateConstraints:@[
        [_searchSurface.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightMD],
        [_searchIcon.leadingAnchor constraintEqualToAnchor:_searchSurface.leadingAnchor constant:14.0],
        [_searchIcon.centerYAnchor constraintEqualToAnchor:_searchSurface.centerYAnchor],
        [_searchIcon.widthAnchor constraintEqualToConstant:20],
        [_searchIcon.heightAnchor constraintEqualToConstant:20],
        [_searchField.leadingAnchor constraintEqualToAnchor:_searchIcon.trailingAnchor constant:10.0],
        [_searchField.trailingAnchor constraintEqualToAnchor:_searchSurface.trailingAnchor constant:-10.0],
        [_searchField.topAnchor constraintEqualToAnchor:_searchSurface.topAnchor constant:10.0],
        [_searchField.bottomAnchor constraintEqualToAnchor:_searchSurface.bottomAnchor constant:-10.0]
    ]];
    [_finderStack addArrangedSubview:_searchSurface];

    _kindButton = PPCareButton(@"petCare.petKind");
    _filterButton = PPCareButton(@"petCare.filters");
    _kindButton.showsMenuAsPrimaryAction = YES;
    _filterButton.showsMenuAsPrimaryAction = YES;
    _kindChevron = PPCareAttachDisclosureChevron(_kindButton);
    _filterChevron = PPCareAttachDisclosureChevron(_filterButton);
    _scopeStack = [[UIStackView alloc] initWithArrangedSubviews:@[_kindButton, _filterButton]];
    _scopeStack.spacing = PPSpaceSM;
    _scopeStack.distribution = UIStackViewDistributionFillEqually;
    [_finderStack addArrangedSubview:_scopeStack];
    [_finderStack setCustomSpacing:PPSpaceMD afterView:_scopeStack];

    _consoleDivider = [[UIView alloc] init];
    _consoleDivider.translatesAutoresizingMaskIntoConstraints = NO;
    _consoleDivider.isAccessibilityElement = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_consoleDivider.heightAnchor constraintEqualToConstant:0.5]
    ]];
    [_finderStack addArrangedSubview:_consoleDivider];
    [_finderStack setCustomSpacing:6.0 afterView:_consoleDivider];

    _resultDot = [[UIView alloc] init];
    _resultDot.translatesAutoresizingMaskIntoConstraints = NO;
    _resultDot.layer.cornerRadius = 3.5;
    _resultDot.isAccessibilityElement = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_resultDot.widthAnchor constraintEqualToConstant:7.0],
        [_resultDot.heightAnchor constraintEqualToConstant:7.0]
    ]];
    _resultLabel = PPCareLabel();
    _resultLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _resultCluster = [[UIStackView alloc] initWithArrangedSubviews:@[_resultDot, _resultLabel]];
    _resultCluster.axis = UILayoutConstraintAxisHorizontal;
    _resultCluster.alignment = UIStackViewAlignmentCenter;
    _resultCluster.spacing = 7.0;
    [_resultCluster setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [_resultLabel setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    _resetFiltersButton = PPCareButton(@"petCare.resetFilters");
    _resetFiltersButton.hidden = YES;
    [_resetFiltersButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_resetFiltersButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    _refreshButton = PPCareButton(@"petCare.refresh");
    _activity = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _activity.hidesWhenStopped = YES;
    [_refreshButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_refreshButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    _resultActionsStack = [[UIStackView alloc] initWithArrangedSubviews:@[_resetFiltersButton, _activity, _refreshButton]];
    _resultActionsStack.axis = UILayoutConstraintAxisHorizontal;
    _resultActionsStack.alignment = UIStackViewAlignmentCenter;
    _resultActionsStack.spacing = PPSpaceXS;
    [_resultActionsStack setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_resultActionsStack setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    _resultStack = [[UIStackView alloc] initWithArrangedSubviews:@[_resultCluster, _resultActionsStack]];
    _resultStack.alignment = UIStackViewAlignmentCenter;
    _resultStack.spacing = PPSpaceSM;
    [_finderStack addArrangedSubview:_resultStack];

    [_stack addArrangedSubview:_finderConsoleSurface];
    [_stack setCustomSpacing:PPSpaceSM afterView:_finderConsoleSurface];

    _retainedLabel = PPCareLabel();
    [_stack addArrangedSubview:_retainedLabel];

    _stateSurface = [[UIView alloc] init];
    PPApplyContinuousCorners(_stateSurface, PPCornerCard);
    _stateStack = [[UIStackView alloc] init];
    _stateStack.translatesAutoresizingMaskIntoConstraints = NO;
    _stateStack.axis = UILayoutConstraintAxisVertical;
    _stateStack.spacing = PPSpaceMD;
    [_stateSurface addSubview:_stateStack];
    NSLayoutConstraint *stateBottom = [_stateStack.bottomAnchor constraintEqualToAnchor:_stateSurface.bottomAnchor constant:-PPSpaceLG];
    stateBottom.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        [_stateStack.topAnchor constraintEqualToAnchor:_stateSurface.topAnchor constant:PPSpaceXL],
        [_stateStack.leadingAnchor constraintEqualToAnchor:_stateSurface.leadingAnchor constant:PPSpaceLG],
        [_stateStack.trailingAnchor constraintEqualToAnchor:_stateSurface.trailingAnchor constant:-PPSpaceLG],
        stateBottom
    ]];
    UIView *iconLine = [[UIView alloc] init];
    _stateIcon = [[UIImageView alloc] init];
    _stateIcon.translatesAutoresizingMaskIntoConstraints = NO;
    _stateIcon.contentMode = UIViewContentModeScaleAspectFit;
    _stateIcon.isAccessibilityElement = NO;
    [iconLine addSubview:_stateIcon];
    [NSLayoutConstraint activateConstraints:@[
        [_stateIcon.leadingAnchor constraintEqualToAnchor:iconLine.leadingAnchor],
        [_stateIcon.topAnchor constraintEqualToAnchor:iconLine.topAnchor],
        [_stateIcon.bottomAnchor constraintEqualToAnchor:iconLine.bottomAnchor],
        [_stateIcon.widthAnchor constraintEqualToConstant:32],
        [_stateIcon.heightAnchor constraintEqualToConstant:32]
    ]];
    [_stateStack addArrangedSubview:iconLine];
    _stateTitle = PPCareLabel();
    _stateTitle.accessibilityTraits = UIAccessibilityTraitHeader;
    _stateMessage = PPCareLabel();
    [_stateStack addArrangedSubview:_stateTitle];
    [_stateStack setCustomSpacing:PPSpaceXS afterView:_stateTitle];
    [_stateStack addArrangedSubview:_stateMessage];
    _primaryButton = PPCareButton(@"petCare.recovery");
    [_stateStack addArrangedSubview:_primaryButton];
    [_stack addArrangedSubview:_stateSurface];
    _alternateButton = PPCareButton(@"petCare.otherSection");
    [_stack addArrangedSubview:_alternateButton];
    return self;
}

- (void)styleButton:(UIButton *)button title:(NSString *)title symbol:(NSString *)symbol selected:(BOOL)selected filled:(BOOL)filled
{
    UIButtonConfiguration *configuration = [UIButtonConfiguration plainButtonConfiguration];
    configuration.title = title;
    configuration.image = symbol.length ? [UIImage systemImageNamed:symbol] : nil;
    configuration.imagePadding = PPSpaceSM;
    configuration.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceMD, PPSpaceMD, PPSpaceMD);
    configuration.baseForegroundColor = selected ? PPPetCareAccentTextColor() : PPPetCareSecondaryTextColor();
    configuration.background.backgroundColor = filled ? PPPetCareActiveChipBackgroundColor() : UIColor.clearColor;
    configuration.background.cornerRadius = PPCornerSmall;
    UIFont *font = PPCareFont(PPFontCallout, UIFontTextStyleCallout, selected, self.traitCollection);
    configuration.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
        NSMutableDictionary *result = [attributes mutableCopy];
        result[NSFontAttributeName] = font;
        return result;
    };
    button.backgroundColor = UIColor.clearColor;
    button.layer.borderWidth = 0.0;
    button.layer.borderColor = nil;
    button.configuration = configuration;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.textAlignment = [Language alignmentForCurrentLanguage];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    button.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
}

- (void)pp_searchEditingDidBegin
{
    _searchFocused = YES;
    [self pp_updateSearchWellAppearanceAnimated:YES];
}

- (void)pp_searchEditingDidEnd
{
    _searchFocused = NO;
    [self pp_updateSearchWellAppearanceAnimated:YES];
}

- (void)pp_searchTextVisualChanged
{
    [self pp_updateSearchWellAppearanceAnimated:NO];
    [self pp_updateResetButtonVisibility];
}

- (BOOL)pp_hasActiveSearchOrFilter
{
    NSString *trimmedQuery = [_searchField.text ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return _kindName.length > 0 || _filterName.length > 0 || trimmedQuery.length > 0;
}

- (void)pp_updateResetButtonVisibility
{
    BOOL showReset = !_loading && [self pp_hasActiveSearchOrFilter];
    if (_resetFiltersButton.hidden != !showReset) {
        _resetFiltersButton.hidden = !showReset;
        [self setNeedsLayout];
    }
}

- (void)pp_updateSearchWellAppearanceAnimated:(BOOL)animated
{
    BOOL highContrast = (self.traitCollection.accessibilityContrast == UIAccessibilityContrastHigh);
    BOOL hasQuery = [_searchField.text ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
    BOOL active = _searchFocused || hasQuery;

    UIColor *wellBackground = _searchFocused ? PPPetCareSurfaceColor() : PPPetCareFinderWellColor();
    UIColor *borderColor = _searchFocused
        ? (highContrast ? PPPetCareDarkAccentColor() : PPPetCareAccentColor())
        : PPPetCareCoolBorderColor();
    CGFloat borderWidth = _searchFocused ? (highContrast ? 2.0 : 1.5) : (highContrast ? 1.5 : 1.0);
    UIColor *iconTint = active ? PPPetCareDarkAccentTextColor() : PPPetCareAccentColor();

    void (^apply)(void) = ^{
        self->_searchSurface.backgroundColor = wellBackground;
        [self->_searchSurface pp_setBorderColor:borderColor];
        self->_searchSurface.layer.borderWidth = borderWidth;
        self->_searchIcon.tintColor = iconTint;
    };

    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.18
                              delay:0.0
                            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:apply
                         completion:nil];
    } else {
        apply();
    }
}

- (void)styleSelectorButton:(UIButton *)button
                    chevron:(UIImageView *)chevron
                      title:(NSString *)title
                     symbol:(NSString *)symbol
                   selected:(BOOL)selected
                strokeWidth:(CGFloat)strokeWidth
{
    [self styleButton:button title:title symbol:symbol selected:selected filled:selected];
    UIButtonConfiguration *config = button.configuration;
    config.baseForegroundColor = selected ? PPPetCareActiveChipTextColor() : PPPetCareTextColor();
    config.background.backgroundColor = selected ? PPPetCareActiveChipBackgroundColor() : PPPetCareFinderWellColor();
    config.background.strokeColor = selected ? PPPetCareActiveChipBorderColor() : PPPetCareCoolBorderColor();
    config.background.strokeWidth = selected ? MAX(1.25, strokeWidth) : strokeWidth;
    config.background.cornerRadius = PPCornerSmall;
    config.contentInsets = NSDirectionalEdgeInsetsMake(10.0, 12.0, 10.0, 30.0);
    button.configuration = config;
    chevron.tintColor = selected ? PPPetCareActiveChipTextColor() : PPPetCareSecondaryTextColor();
    button.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    chevron.semanticContentAttribute = button.semanticContentAttribute;
}

- (void)configureForVeterinarians:(BOOL)veterinarians kindName:(NSString *)kindName filterName:(NSString *)filterName count:(NSUInteger)count state:(PPPetCareDiscoveryState)state loading:(BOOL)loading animated:(BOOL)animated
{
    [self configureForSection:veterinarians ? PPPetCareInitialSectionVeterinarians : PPPetCareInitialSectionMedicines
                    kindName:kindName filterName:filterName count:count state:state loading:loading animated:animated];
}

- (void)configureForSection:(PPPetCareInitialSection)section kindName:(NSString *)kindName filterName:(NSString *)filterName count:(NSUInteger)count state:(PPPetCareDiscoveryState)state loading:(BOOL)loading animated:(BOOL)animated
{
    BOOL medicines = section == PPPetCareInitialSectionMedicines;
    BOOL clinics = section == PPPetCareInitialSectionClinics;
    BOOL changedSection = _hasConfiguration && _selectedSection != section;
    _hasConfiguration = YES;
    _selectedSection = section;
    _kindName = [kindName copy];
    _filterName = [filterName copy];
    _count = count;
    _state = state;
    _loading = loading;
    self.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    for (UIView *view in @[_finderConsoleSurface, _finderStack, _searchSurface, _scopeStack, _resultStack, _resultCluster, _resultActionsStack]) {
        view.semanticContentAttribute = self.semanticContentAttribute;
    }
    BOOL accessibility = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    BOOL stackedResults = accessibility ||
        (UIContentSizeCategoryCompareToCategory(self.traitCollection.preferredContentSizeCategory, UIContentSizeCategoryExtraExtraLarge) != NSOrderedAscending);
    _modeStack.axis = accessibility ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _scopeStack.axis = accessibility ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _scopeStack.distribution = accessibility ? UIStackViewDistributionFill : UIStackViewDistributionFillEqually;
    _resultStack.axis = stackedResults ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _resultStack.alignment = stackedResults ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
    _careContainer.hidden = accessibility;
    if (!accessibility) {
        if (_careLottieLoaded) {
            _careLottieView.hidden = NO;
            _careLottieView.alpha = 1.0;
            _careMark.hidden = YES;
            _careMark.alpha = 0.0;
            [self resumeCareAnimationIfNeeded];
        } else {
            _careMark.hidden = NO;
            _careMark.alpha = 1.0;
            _careLottieView.hidden = YES;
            _careLottieView.alpha = 0.0;
        }
    }
    _title.text = kLang(@"pet_care_discovery_title");
    _subtitle.text = kLang(medicines ? @"pet_care_discovery_medicines" : (clinics ? @"pet_care_discovery_clinics" : @"pet_care_discovery_vets"));
    _title.font = PPCareFont(PPFontTitle1, UIFontTextStyleTitle1, YES, self.traitCollection);
    _subtitle.font = PPCareFont(PPFontSubheadline, UIFontTextStyleSubheadline, NO, self.traitCollection);
    _resultLabel.font = PPCareFont(PPFontFootnote, UIFontTextStyleFootnote, YES, self.traitCollection);
    _retainedLabel.font = PPCareFont(PPFontFootnote, UIFontTextStyleFootnote, NO, self.traitCollection);
    _stateTitle.font = PPCareFont(PPFontTitle2, UIFontTextStyleTitle2, YES, self.traitCollection);
    _stateMessage.font = PPCareFont(PPFontBody, UIFontTextStyleBody, NO, self.traitCollection);
    for (UILabel *label in @[_title, _subtitle, _resultLabel, _retainedLabel, _stateTitle, _stateMessage]) {
        label.textAlignment = [Language alignmentForCurrentLanguage];
        if (label == _title || label == _stateTitle) {
            label.textColor = PPPetCareTextColor();
        } else if (label == _retainedLabel) {
            label.textColor = PPPetCareDarkAccentTextColor();
        } else {
            label.textColor = PPPetCareSecondaryTextColor();
        }
    }
    _careMark.tintColor = PPPetCareDarkAccentColor();
    _stateIcon.tintColor = (state == PPPetCareDiscoveryStateError)
        ? PPPetCareDynamicHex(255.0, 59.0, 48.0, 1.0, 255.0, 69.0, 58.0, 1.0)
        : PPPetCareAccentColor();
    _modeSeparator.backgroundColor = PPPetCareSeparatorColor();
    _selectionLine.backgroundColor = PPPetCareAccentColor();

    BOOL dark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    BOOL highContrast = (self.traitCollection.accessibilityContrast == UIAccessibilityContrastHigh);
    _finderConsoleSurface.backgroundColor = PPPetCareSurfaceColor();
    [_finderConsoleSurface pp_setBorderColor:PPPetCareCoolBorderColor()];
    _finderConsoleSurface.layer.borderWidth = highContrast ? 1.5 : 1.0;
    [_finderConsoleSurface pp_setShadowColor:PPPetsUIShadowColor()];
    _finderConsoleSurface.layer.shadowOpacity = dark ? 0.0 : 0.045;
    _finderConsoleSurface.layer.shadowRadius = 12.0;
    _finderConsoleSurface.layer.shadowOffset = CGSizeMake(0.0, 3.0);
    _consoleDivider.backgroundColor = PPPetCareCoolBorderColor();

    [self pp_updateSearchWellAppearanceAnimated:NO];
    _stateSurface.backgroundColor = PPPetCareSurfaceColor();
    [_stateSurface pp_setBorderColor:PPPetCareBorderColor()];
    _stateSurface.layer.borderWidth = highContrast ? 1.5 : 1.0;
    _stateSurface.layer.cornerRadius = PPCornerSmall;
    _searchField.textColor = PPPetCareTextColor();
    _searchField.tintColor = PPPetCareAccentColor();
    _searchField.font = PPCareFont(PPFontBody, UIFontTextStyleBody, NO, self.traitCollection);
    _searchField.textAlignment = [Language alignmentForCurrentLanguage];
    _searchField.semanticContentAttribute = self.semanticContentAttribute;
    NSString *placeholder = kLang(medicines ? @"pet_care_search_medicines" : (clinics ? @"pet_care_search_clinics" : @"pet_care_search_vets"));
    _searchField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder attributes:@{NSForegroundColorAttributeName: [PPPetCareSecondaryTextColor() colorWithAlphaComponent:0.85]}];
    _searchField.accessibilityLabel = placeholder;

    NSArray<UIButton *> *sectionButtons = @[_medicineButton, _vetsButton, _clinicsButton];
    NSArray<NSString *> *sectionTitles = @[@"pet_care_medicines", @"pet_care_veterinarians", @"pet_care_clinics"];
    NSArray<NSString *> *sectionSymbols = @[@"pills", @"stethoscope", @"building.2.crop.circle"];
    for (NSUInteger index = 0; index < sectionButtons.count; index++) {
        UIButton *button = sectionButtons[index];
        BOOL selected = button.tag == section;
        [self styleButton:button title:kLang(sectionTitles[index]) symbol:accessibility && selected ? @"checkmark.circle.fill" : sectionSymbols[index] selected:selected filled:NO];
        // Stacked symbols leave room for three translated titles on compact phones.
        UIButtonConfiguration *configuration = button.configuration;
        configuration.baseForegroundColor = selected ? PPPetCareAccentTextColor() : PPPetCareSecondaryTextColor();
        configuration.imagePlacement = accessibility ? NSDirectionalRectEdgeLeading : NSDirectionalRectEdgeTop;
        configuration.titleAlignment = accessibility ? UIButtonConfigurationTitleAlignmentLeading : UIButtonConfigurationTitleAlignmentCenter;
        configuration.imagePadding = PPSpaceXS;
        configuration.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceXS, PPSpaceMD, PPSpaceXS);
        button.configuration = configuration;
        button.contentHorizontalAlignment = accessibility ? UIControlContentHorizontalAlignmentLeading : UIControlContentHorizontalAlignmentCenter;
        button.titleLabel.textAlignment = accessibility ? [Language alignmentForCurrentLanguage] : NSTextAlignmentCenter;
        button.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
        button.selected = selected;
    }
    CGFloat chipStrokeWidth = highContrast ? 1.5 : 1.0;

    BOOL kindActive = kindName.length > 0;
    [self styleSelectorButton:_kindButton
                      chevron:_kindChevron
                        title:kindActive ? kindName : kLang(@"pet_care_all_pets")
                       symbol:kindActive ? @"pawprint.fill" : @"pawprint"
                     selected:kindActive
                  strokeWidth:chipStrokeWidth];

    BOOL filterActive = filterName.length > 0;
    [self styleSelectorButton:_filterButton
                      chevron:_filterChevron
                        title:filterActive ? filterName : kLang(@"pet_care_filter_by")
                       symbol:filterActive ? @"line.3.horizontal.decrease.circle.fill" : @"slider.horizontal.3"
                     selected:filterActive
                  strokeWidth:chipStrokeWidth];

    _kindButton.accessibilityLabel = kLang(@"pet_care_kind_filter");
    _kindButton.accessibilityValue = kindActive ? kindName : kLang(@"pet_care_all_pets");
    _filterButton.accessibilityValue = filterActive ? filterName : kLang(@"pet_care_filter_all");

    [self styleButton:_resetFiltersButton title:kLang(@"Reset") symbol:@"xmark.circle.fill" selected:YES filled:YES];
    UIButtonConfiguration *resetConfig = _resetFiltersButton.configuration;
    resetConfig.baseForegroundColor = PPPetCareActiveChipTextColor();
    resetConfig.background.backgroundColor = PPPetCareActiveChipBackgroundColor();
    resetConfig.background.strokeColor = PPPetCareActiveChipBorderColor();
    resetConfig.background.strokeWidth = chipStrokeWidth;
    resetConfig.background.cornerRadius = PPCornerSmall;
    resetConfig.imagePadding = 5.0;
    resetConfig.contentInsets = NSDirectionalEdgeInsetsMake(7.0, 12.0, 7.0, 12.0);
    UIFont *resetFont = PPCareFont(PPFontFootnote, UIFontTextStyleFootnote, YES, self.traitCollection);
    resetConfig.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
        NSMutableDictionary *result = [attributes mutableCopy];
        result[NSFontAttributeName] = resetFont;
        return result;
    };
    _resetFiltersButton.configuration = resetConfig;
    _resetFiltersButton.accessibilityLabel = kLang(@"pet_care_clear_search_filters");
    [self pp_updateResetButtonVisibility];

    [self styleButton:_refreshButton title:@"" symbol:@"arrow.clockwise" selected:NO filled:NO];
    _refreshButton.tintColor = PPPetCareDarkAccentTextColor();
    _refreshButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
    UIButtonConfiguration *refreshConfig = _refreshButton.configuration;
    refreshConfig.baseForegroundColor = PPPetCareDarkAccentTextColor();
    refreshConfig.imagePadding = 0.0;
    refreshConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    refreshConfig.background.backgroundColor = PPPetCareFinderWellColor();
    refreshConfig.background.strokeColor = PPPetCareCoolBorderColor();
    refreshConfig.background.strokeWidth = chipStrokeWidth;
    refreshConfig.contentInsets = NSDirectionalEdgeInsetsMake(10.0, 10.0, 10.0, 10.0);
    _refreshButton.configuration = refreshConfig;
    _activity.color = PPPetCareAccentColor();
    _resultDot.backgroundColor = loading ? PPPetCareAccentColor() : (count > 0 ? PPPetCareAccentColor() : [PPPetCareSecondaryTextColor() colorWithAlphaComponent:0.45]);
    _resultDot.hidden = NO;
    _refreshButton.accessibilityLabel = kLang(@"pet_care_refresh");
    _refreshButton.enabled = !loading;
    _refreshButton.hidden = loading;
    _activity.hidden = !loading;
    if (loading) [_activity startAnimating]; else [_activity stopAnimating];
    if (loading) {
        _resultLabel.text = kLang(count > 0 ? @"pet_care_refreshing" : @"pet_care_loading");
    } else if (count > 0) {
        NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
        formatter.locale = [NSLocale localeWithLocaleIdentifier:Language.isRTL ? @"ar" : @"en"];
        formatter.numberStyle = NSNumberFormatterDecimalStyle;
        _resultLabel.text = [NSString stringWithFormat:kLang(@"pet_care_results_format"), [formatter stringFromNumber:@(count)]];
    } else {
        _resultLabel.text = kLang(medicines ? @"pet_care_medicine_title" : (clinics ? @"pet_care_clinics_title" : @"pet_care_vets_title"));
    }
    _retainedLabel.text = kLang(@"pet_care_retained_error");
    _retainedLabel.hidden = state != PPPetCareDiscoveryStateRetainedError;
    BOOL showsState = state != PPPetCareDiscoveryStateResults && state != PPPetCareDiscoveryStateRetainedError;
    _stateSurface.hidden = !showsState;
    _alternateButton.hidden = !showsState || loading;
    _primaryButton.hidden = loading;
    NSString *symbol = medicines ? @"pills" : (clinics ? @"building.2.crop.circle" : @"stethoscope");
    NSString *titleKey = medicines ? @"pet_care_directory_empty_medicines" : (clinics ? @"pet_care_directory_empty_clinics" : @"pet_care_directory_empty_vets");
    NSString *messageKey = medicines ? @"pet_care_directory_empty_medicines_body" : (clinics ? @"pet_care_directory_empty_clinics_body" : @"pet_care_directory_empty_vets_body");
    NSString *actionKey = @"pet_care_refresh";
    if (state == PPPetCareDiscoveryStateLoading) {
        titleKey = @"pet_care_loading_title";
        messageKey = @"pet_care_loading_body";
    } else if (state == PPPetCareDiscoveryStateError) {
        symbol = @"wifi.exclamationmark";
        titleKey = @"pet_care_load_error";
        messageKey = @"pet_care_load_error_body";
        actionKey = @"pet_care_retry";
    } else if (state == PPPetCareDiscoveryStateNoMatches) {
        symbol = @"magnifyingglass";
        titleKey = @"pet_care_no_matches";
        messageKey = @"pet_care_no_matches_body";
        actionKey = @"pet_care_clear_search_filters";
    }
    _stateIcon.image = [UIImage systemImageNamed:symbol];
    _stateTitle.text = kLang(titleKey);
    _stateMessage.text = kLang(messageKey);
    [self styleButton:_primaryButton title:kLang(actionKey) symbol:state == PPPetCareDiscoveryStateNoMatches ? @"line.3.horizontal.decrease" : @"arrow.clockwise" selected:YES filled:YES];
    UIButtonConfiguration *primaryConfig = _primaryButton.configuration;
    primaryConfig.baseForegroundColor = UIColor.whiteColor;
    primaryConfig.background.backgroundColor = PPPetCareDarkAccentColor();
    primaryConfig.background.cornerRadius = PPCornerSmall;
    _primaryButton.configuration = primaryConfig;

    NSString *alternateKey = section == PPPetCareInitialSectionVeterinarians ? @"pet_care_explore_medicines" : @"pet_care_explore_vets";
    [self styleButton:_alternateButton title:kLang(alternateKey) symbol:Language.isRTL ? @"arrow.left" : @"arrow.right" selected:NO filled:NO];
    UIButtonConfiguration *alternateConfig = _alternateButton.configuration;
    alternateConfig.baseForegroundColor = PPPetCareTextColor();
    alternateConfig.background.backgroundColor = PPPetCareSecondarySurfaceColor();
    alternateConfig.background.strokeColor = PPPetCareBorderColor();
    alternateConfig.background.strokeWidth = chipStrokeWidth;
    alternateConfig.background.cornerRadius = PPCornerSmall;
    _alternateButton.configuration = alternateConfig;
    _primaryButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;

    UIButton *selection = medicines ? _medicineButton : (clinics ? _clinicsButton : _vetsButton);
    [_selectionCenter setActive:NO];
    [_selectionWidth setActive:NO];
    _selectionCenter = [_selectionLine.centerXAnchor constraintEqualToAnchor:selection.centerXAnchor];
    _selectionWidth = [_selectionLine.widthAnchor constraintEqualToAnchor:selection.widthAnchor];
    [NSLayoutConstraint activateConstraints:@[_selectionCenter, _selectionWidth]];
    _selectionLine.hidden = accessibility;
    if (changedSection && animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            [self layoutIfNeeded];
        } completion:nil];
    }
    [self setNeedsLayout];
}

- (void)pp_updateContentWidthForWidth:(CGFloat)width
{
    if (width <= 0.0) return;
    CGFloat contentWidth = MIN(920.0, MAX(1.0, width - 2.0 * PPScreenMargin));
    if (!_contentWidthConstraint.active || fabs(_contentWidthConstraint.constant - contentWidth) > 0.01) {
        _contentWidthConstraint.constant = contentWidth;
        _contentWidthConstraint.active = YES;
    }
}

- (CGFloat)fittingHeightForWidth:(CGFloat)width
{
    if (width <= 0.0) return 0.0;
    [self pp_updateContentWidthForWidth:width];
    return ceil([self systemLayoutSizeFittingSize:CGSizeMake(width, 0)
                  withHorizontalFittingPriority:UILayoutPriorityRequired
                        verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height);
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    if (_rawCareLottieJSON && [self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
        [self pp_applyCareLottieForCurrentTraitCollection];
    }
    [_finderConsoleSurface pp_resolveLayerColors];
    [_searchSurface pp_resolveLayerColors];
    if (_hasConfiguration) {
        [self configureForSection:_selectedSection kindName:_kindName filterName:_filterName count:_count state:_state loading:_loading animated:NO];
    }
}

#pragma mark - Layout & Lifecycle

- (void)layoutSubviews
{
    [self pp_updateContentWidthForWidth:CGRectGetWidth(self.bounds)];
    [super layoutSubviews];
    if (_careLottieLoaded && _careLottieView && !CGRectIsEmpty(_careLottieView.bounds)) {
        if (![_careLottieView isAnimationPlaying] && !_careContainer.hidden && !_careLottieView.hidden) {
            [_careLottieView play];
        }
    }
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window) {
        [self resumeCareAnimationIfNeeded];
    }
}

- (void)resumeCareAnimationIfNeeded
{
    if (_careLottieLoaded && _careLottieView && !_careContainer.hidden && !_careLottieView.hidden) {
        if (![_careLottieView isAnimationPlaying]) {
            [_careLottieView play];
        }
    }
}

#pragma mark - Lottie Animation

static NSArray<NSNumber *> *PPPetCareLottieRGBA(UIColor *color, UITraitCollection *traits)
{
    UIColor *resolved = [color resolvedColorWithTraitCollection:traits];
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![resolved getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat white = 0;
        if ([resolved getWhite:&white alpha:&a]) {
            r = g = b = white;
        }
    }
    return @[@(r), @(g), @(b), @(a)];
}

static NSDictionary *PPPetCareRetintedECGJSON(NSDictionary *rawJSON, UITraitCollection *traits)
{
    if (![rawJSON isKindOfClass:NSDictionary.class] || rawJSON.count == 0) {
        return rawJSON;
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:rawJSON options:0 error:nil];
    if (!data) {
        return rawJSON;
    }
    NSMutableDictionary *mutableJSON = [NSJSONSerialization JSONObjectWithData:data
                                                                     options:NSJSONReadingMutableContainers
                                                                       error:nil];
    if (![mutableJSON isKindOfClass:NSMutableDictionary.class]) {
        return rawJSON;
    }

    BOOL dark = (traits.userInterfaceStyle == UIUserInterfaceStyleDark);
    NSArray<NSNumber *> *baselineColor = dark
        ? @[@0.9622, @0.9252, @0.9178, @1.0]
        : PPPetCareLottieRGBA([PPPetCareSecondaryTextColor() colorWithAlphaComponent:0.42], traits);
    NSArray<NSNumber *> *pulseColor = PPPetCareLottieRGBA(PPPetCareDarkAccentTextColor(), traits);
    NSArray<NSNumber *> *dotColor = dark
        ? PPPetCareLottieRGBA(PPPetCareTextColor(), traits)
        : PPPetCareLottieRGBA(PPPetCareDarkAccentColor(), traits);
    NSArray<NSNumber *> *blurStrokeColor = dark
        ? @[@0.0706, @0.2000, @0.2196, @1.0]
        : PPPetCareLottieRGBA([PPPetCareDarkAccentColor() colorWithAlphaComponent:0.25], traits);

    NSArray *layers = [mutableJSON[@"layers"] isKindOfClass:NSArray.class] ? mutableJSON[@"layers"] : nil;
    for (id layerObj in layers) {
        if (![layerObj isKindOfClass:NSMutableDictionary.class]) continue;
        NSMutableDictionary *layer = (NSMutableDictionary *)layerObj;
        NSInteger ind = [layer[@"ind"] integerValue];
        NSArray *shapes = [layer[@"shapes"] isKindOfClass:NSArray.class] ? layer[@"shapes"] : nil;
        for (id groupObj in shapes) {
            if (![groupObj isKindOfClass:NSMutableDictionary.class]) continue;
            NSArray *items = [groupObj[@"it"] isKindOfClass:NSArray.class] ? groupObj[@"it"] : nil;
            for (id itemObj in items) {
                if (![itemObj isKindOfClass:NSMutableDictionary.class]) continue;
                NSMutableDictionary *item = (NSMutableDictionary *)itemObj;
                NSString *ty = item[@"ty"];
                NSMutableDictionary *colorDict = [item[@"c"] isKindOfClass:NSMutableDictionary.class] ? item[@"c"] : nil;
                if (!colorDict) continue;
                if (ind == 5 && [ty isEqualToString:@"st"]) {
                    colorDict[@"k"] = baselineColor;
                } else if (ind == 2 && [ty isEqualToString:@"st"]) {
                    colorDict[@"k"] = pulseColor;
                } else if (ind == 1 && [ty isEqualToString:@"fl"]) {
                    colorDict[@"k"] = dotColor;
                } else if (ind == 3 && [ty isEqualToString:@"fl"]) {
                    colorDict[@"k"] = pulseColor;
                } else if (ind == 4 && [ty isEqualToString:@"st"]) {
                    colorDict[@"k"] = blurStrokeColor;
                }
            }
        }
    }
    return mutableJSON;
}

- (void)pp_applyCareLottieForCurrentTraitCollection
{
    if (!_rawCareLottieJSON) {
        return;
    }
    UIUserInterfaceStyle style = self.traitCollection.userInterfaceStyle;
    if (_careLottieLoaded && _lastCareLottieStyle == style) {
        return;
    }
    NSDictionary *themedJSON = PPPetCareRetintedECGJSON(_rawCareLottieJSON, self.traitCollection) ?: _rawCareLottieJSON;
    LOTComposition *composition = [LOTComposition animationFromJSON:themedJSON];
    if (!composition) {
        return;
    }

    _lastCareLottieStyle = style;
    _careLottieLoaded = YES;
    [_careLottieView setSceneModel:composition];
    _careLottieView.loopAnimation = YES;
    _careLottieView.autoReverseAnimation = NO;
    _careLottieView.animationSpeed = 0.5;
    _careLottieView.animationProgress = 0.0;
    _careLottieView.hidden = NO;

    [self layoutIfNeeded];
    [_careLottieView layoutIfNeeded];
    [_careLottieView play];
}

- (void)pp_loadCareLottieAnimation
{
    __weak typeof(self) weakSelf = self;
    void (^applyLottieJSON)(NSDictionary *) = ^(NSDictionary *jsonDict) {
        if (![jsonDict isKindOfClass:[NSDictionary class]] || jsonDict.count == 0) {
            NSLog(@"⚠️ PPPetCareDiscoveryView: Invalid JSON dictionary for ecg1.json");
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;

            self->_rawCareLottieJSON = [jsonDict copy];
            self->_lastCareLottieStyle = UIUserInterfaceStyleUnspecified;
            [self pp_applyCareLottieForCurrentTraitCollection];
            if (!self->_careLottieLoaded) {
                NSLog(@"⚠️ PPPetCareDiscoveryView: Failed to build LOTComposition for ecg1.json");
                return;
            }

            [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
                self->_careLottieView.alpha = 1.0;
                self->_careMark.alpha = 0.0;
            } completion:^(BOOL finished) {
                self->_careMark.hidden = YES;
            }];
        });
    };

    // Tier 1: Check bundled resource first (instant offline/online load)
    NSString *bundledPath = [[NSBundle mainBundle] pathForResource:@"ecg1" ofType:@"json"];
    if (bundledPath.length > 0) {
        NSData *localData = [NSData dataWithContentsOfFile:bundledPath];
        if (localData.length > 0) {
            NSError *jsonErr = nil;
            NSDictionary *localJSON = [NSJSONSerialization JSONObjectWithData:localData options:kNilOptions error:&jsonErr];
            if (localJSON && !jsonErr && [localJSON isKindOfClass:[NSDictionary class]]) {
                NSLog(@"✅ PPPetCareDiscoveryView: Loaded ecg1.json from app bundle");
                applyLottieJSON(localJSON);
                return;
            }
        }
    }

    // Tier 2: Check YYCache (cache key used by AppClasses & Styling)
    YYCache *cache = [[YYCache alloc] initWithName:@"LottieJSONCache"];
    NSString *cacheKey = @"lottie_LottieAnimations/ecg1.json";
    NSDictionary *cachedJSON = (NSDictionary *)[cache objectForKey:cacheKey];
    if (cachedJSON && [cachedJSON isKindOfClass:[NSDictionary class]]) {
        NSLog(@"✅ PPPetCareDiscoveryView: Loaded ecg1.json from cache");
        applyLottieJSON(cachedJSON);
        return;
    }

    // Tier 3: Fetch via Firebase Storage SDK (canonical path "LottieAnimations/ecg1.json")
    [AppClasses fetchLottieJSONFromFirebasePath:@"LottieAnimations/ecg1.json" completion:^(NSDictionary * _Nonnull jsonDict, NSError * _Nonnull error) {
        if (jsonDict && !error) {
            NSLog(@"✅ PPPetCareDiscoveryView: Downloaded ecg1.json via Firebase Storage SDK");
            applyLottieJSON(jsonDict);
            return;
        }

        NSLog(@"⚠️ PPPetCareDiscoveryView: FIRStorage download failed (%@), falling back to direct HTTPS fetch...", error.localizedDescription);

        // Tier 4: Direct HTTPS download fallback (bypasses SDK App Check & Auth constraints)
        NSURL *publicURL = [NSURL URLWithString:@"https://firebasestorage.googleapis.com/v0/b/pure-pets-49199.firebasestorage.app/o/LottieAnimations%2Fecg1.json?alt=media"];
        NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithURL:publicURL completionHandler:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable httpError) {
            if (data && !httpError) {
                NSError *parseError = nil;
                NSDictionary *downloadedJSON = [NSJSONSerialization JSONObjectWithData:data options:kNilOptions error:&parseError];
                if (downloadedJSON && !parseError && [downloadedJSON isKindOfClass:[NSDictionary class]]) {
                    NSLog(@"✅ PPPetCareDiscoveryView: Downloaded ecg1.json via direct HTTPS");
                    [cache setObject:downloadedJSON forKey:cacheKey];
                    applyLottieJSON(downloadedJSON);
                    return;
                }
            }

            NSLog(@"❌ PPPetCareDiscoveryView: All sources failed for ecg1.json: %@", httpError.localizedDescription ?: error.localizedDescription);
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                self->_careLottieLoaded = NO;
                self->_careMark.hidden = NO;
                self->_careMark.alpha = 1.0;
                self->_careLottieView.hidden = YES;
                self->_careLottieView.alpha = 0.0;
            });
        }];
        [task resume];
    }];
}

- (UIImageView *)careMark
{
    return _careMark;
}

- (LOTAnimationView *)careLottieView
{
    return _careLottieView;
}

- (UIView *)careContainer
{
    return _careContainer;
}

@end
