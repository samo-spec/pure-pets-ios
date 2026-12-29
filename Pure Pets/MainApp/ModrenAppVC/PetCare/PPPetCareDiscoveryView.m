#import "PPPetCareDiscoveryView.h"
#import "PetCareHelpers.h"
#import "PPDesignTokens.h"
#import "AppClasses.h"
#import <Pure_Pets-Swift.h>

static UIFont *PPCareFont(CGFloat size, UIFontTextStyle style, BOOL emphasized, UITraitCollection *traits)
{
    UIFont *font = emphasized ? [GM boldFontWithSize:size] : [GM MidFontWithSize:size];
    return [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:font compatibleWithTraitCollection:traits];
}

// Care Studio: solid clinical surfaces with no decorative gradient or heavy shadow.
static UIColor *PPPetCareCareStudioSurface(void)
{
    return PPPetCareDynamicHex(255, 255, 255, 1, 33, 25, 28, 1);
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
    UIStackView *_modeStack;
    UIStackView *_deckStack;
    NSLayoutConstraint *_deckContentWidthConstraint;
    UIStackView *_navigationRow;
    UILabel *_navigationTitle;
    UIView *_sectionRail;
    UIView *_sectionIndicator;
    UIView *_sectionBaseline;
    UIView *_finderConsoleSurface;
    CAGradientLayer *_deckTintLayer;
    UIStackView *_finderStack;
    UIStackView *_intro;
    UIStackView *_introCopy;
    UIImageView *_companions;
    UIView *_headerTransition;
    NSLayoutConstraint *_artWidth;
    NSLayoutConstraint *_deckBottom;
    UIStackView *_filterRow;
    UIStackView *_inlineRefresh;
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
    UIView *_stateSurface;
    UIStackView *_stateStack;
    UIImageView *_stateIcon;
    UILabel *_stateTitle;
    UILabel *_stateMessage;
    UIActivityIndicatorView *_activity;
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

    _title = PPCareLabel();
    _title.accessibilityTraits = UIAccessibilityTraitHeader;
    _subtitle = PPCareLabel();
    _introCopy = [[UIStackView alloc] initWithArrangedSubviews:@[_title, _subtitle]];
    _introCopy.axis = UILayoutConstraintAxisVertical;
    _introCopy.spacing = 3.0;
    // Care Atlas: a local, section-aware medical seal; no network or idle animation.
    _careContainer = [[UIView alloc] init];
    _careContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _careContainer.accessibilityIdentifier = @"petCare.atlas";
    _careContainer.isAccessibilityElement = NO;
    PPApplyContinuousCorners(_careContainer, PPCornerSmall);
    _careContainer.backgroundColor = PPPetCareActiveChipBackgroundColor();
    [_careContainer setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_careContainer setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    _careMark = [[UIImageView alloc] init];
    _careMark.translatesAutoresizingMaskIntoConstraints = NO;
    _careMark.contentMode = UIViewContentModeScaleAspectFit;
    _careMark.isAccessibilityElement = NO;
    [_careContainer addSubview:_careMark];
    UIView *accent = [[UIView alloc] init];
    accent.translatesAutoresizingMaskIntoConstraints = NO;
    accent.backgroundColor = PPPetCareDarkAccentColor();
    accent.layer.cornerRadius = 2;
    accent.isAccessibilityElement = NO;
    [_careContainer addSubview:accent];
    accent.hidden = YES;
    NSLayoutConstraint *markWidth = [_careContainer.widthAnchor constraintEqualToConstant:48.0];
    NSLayoutConstraint *markHeight = [_careContainer.heightAnchor constraintEqualToConstant:48.0];
    markWidth.priority = markHeight.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        markWidth, markHeight,
        [_careMark.centerXAnchor constraintEqualToAnchor:_careContainer.centerXAnchor],
        [_careMark.centerYAnchor constraintEqualToAnchor:_careContainer.centerYAnchor],
        [_careMark.widthAnchor constraintEqualToConstant:24.0],
        [_careMark.heightAnchor constraintEqualToConstant:24.0],
        [accent.centerXAnchor constraintEqualToAnchor:_careContainer.centerXAnchor],
        [accent.bottomAnchor constraintEqualToAnchor:_careContainer.bottomAnchor constant:-9.0],
        [accent.widthAnchor constraintEqualToConstant:16.0],
        [accent.heightAnchor constraintEqualToConstant:4.0]
    ]];
    _companions = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"PPCareCompanions"]];
    _companions.contentMode = UIViewContentModeScaleAspectFit;
    _companions.isAccessibilityElement = NO;
    _companions.hidden = YES;
    _artWidth = [_companions.widthAnchor constraintEqualToConstant:150.0];
    _artWidth.priority = 999;
    [_companions setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [_companions setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisVertical];
    [NSLayoutConstraint activateConstraints:@[
        _artWidth, [_companions.heightAnchor constraintEqualToAnchor:_companions.widthAnchor multiplier:139.0 / 190.0]
    ]];
    _intro = [[UIStackView alloc] initWithArrangedSubviews:@[_introCopy, _careContainer, _companions]];
    _intro.alignment = UIStackViewAlignmentCenter;
    _intro.spacing = 12.0;

    _medicineButton = PPCareButton(@"petCare.medicines");
    _vetsButton = PPCareButton(@"petCare.veterinarians");
    _clinicsButton = PPCareButton(@"petCare.clinics");
    _medicineButton.tag = PPPetCareInitialSectionMedicines;
    _vetsButton.tag = PPPetCareInitialSectionVeterinarians;
    _clinicsButton.tag = PPPetCareInitialSectionClinics;
    _modeStack = [[UIStackView alloc] initWithArrangedSubviews:@[_medicineButton, _vetsButton, _clinicsButton]];
    _modeStack.axis = UILayoutConstraintAxisHorizontal;
    _modeStack.distribution = UIStackViewDistributionFillEqually;
    // One segmented rail. The moving indicator is purely decorative;
    // the three existing native buttons remain the sole selection controls.
    _modeStack.spacing = PPSpaceXS;
    _modeStack.translatesAutoresizingMaskIntoConstraints = NO;
    _sectionRail = [[UIView alloc] init];
    _sectionRail.accessibilityIdentifier = @"petCare.sectionRail";
    _sectionRail.backgroundColor = UIColor.clearColor;
    _sectionRail.clipsToBounds = NO;
    _sectionBaseline = [[UIView alloc] init];
    _sectionBaseline.translatesAutoresizingMaskIntoConstraints = NO;
    _sectionBaseline.isAccessibilityElement = NO;
    _sectionIndicator = [[UIView alloc] init];
    _sectionIndicator.userInteractionEnabled = NO;
    _sectionIndicator.isAccessibilityElement = NO;
    _sectionIndicator.layer.cornerRadius = 1.5;
    _sectionIndicator.layer.masksToBounds = YES;
    [_sectionRail addSubview:_sectionBaseline];
    [_sectionRail addSubview:_sectionIndicator];
    [_sectionRail addSubview:_modeStack];
    [NSLayoutConstraint activateConstraints:@[
        [_modeStack.topAnchor constraintEqualToAnchor:_sectionRail.topAnchor constant:PPSpaceMD],
        [_modeStack.bottomAnchor constraintEqualToAnchor:_sectionRail.bottomAnchor constant:-PPSpaceXS],
        [_modeStack.leadingAnchor constraintEqualToAnchor:_sectionRail.leadingAnchor constant:PPSpaceXS],
        [_modeStack.trailingAnchor constraintEqualToAnchor:_sectionRail.trailingAnchor constant:-PPSpaceXS],
        [_sectionBaseline.leadingAnchor constraintEqualToAnchor:_sectionRail.leadingAnchor],
        [_sectionBaseline.trailingAnchor constraintEqualToAnchor:_sectionRail.trailingAnchor],
        [_sectionBaseline.bottomAnchor constraintEqualToAnchor:_sectionRail.bottomAnchor],
        [_sectionBaseline.heightAnchor constraintEqualToConstant:0.5]
    ]];


    _finderConsoleSurface = [[UIView alloc] init];
    [self addSubview:_finderConsoleSurface];
    _finderConsoleSurface.translatesAutoresizingMaskIntoConstraints = NO;
    _finderConsoleSurface.accessibilityIdentifier = @"petCare.finderConsole";
    _finderConsoleSurface.layer.cornerRadius = 0;
    _finderConsoleSurface.layer.masksToBounds = YES;
    _finderConsoleSurface.clipsToBounds = YES;
    _deckTintLayer = [CAGradientLayer layer];
    _deckTintLayer.startPoint = CGPointMake(Language.isRTL ? 1.0 : 0.0, 0.5);
    _deckTintLayer.endPoint = CGPointMake(Language.isRTL ? 0.0 : 1.0, 0.5);
    [_finderConsoleSurface.layer insertSublayer:_deckTintLayer atIndex:0];

    _finderStack = [[UIStackView alloc] init];
    _finderStack.accessibilityIdentifier = @"petCare.workspace";
    _finderStack.translatesAutoresizingMaskIntoConstraints = NO;
    _finderStack.axis = UILayoutConstraintAxisVertical;
    _finderStack.spacing = PPSpaceSM;
    _deckStack = [[UIStackView alloc] init];
    _deckStack.axis = UILayoutConstraintAxisVertical;
    _deckStack.spacing = PPSpaceSM;
    _deckStack.translatesAutoresizingMaskIntoConstraints = NO;
    // Use Order History's full-width stitch over the existing Care colors.
    // The sheet starts square at the bottom of the scallops, outside the content margins.
    UIView *sheet = [[UIView alloc] init];
    sheet.translatesAutoresizingMaskIntoConstraints = NO;
    UIColor *sheetColor = PPPetCareMedicineCanvas();
    sheet.backgroundColor = sheetColor;
    sheet.userInteractionEnabled = NO;
    _headerTransition = [PPStitchedHero compactTransitionViewWithSheetColor:sheetColor
                                                              threadColor:PPPetCareAccentTextColor()];
    _headerTransition.translatesAutoresizingMaskIntoConstraints = NO;
    [_finderConsoleSurface addSubview:_headerTransition];
    [_finderConsoleSurface addSubview:sheet];
    [_finderConsoleSurface addSubview:_deckStack];
    [_deckStack addArrangedSubview:_sectionRail];
    [_deckStack addArrangedSubview:_finderStack];
    _deckContentWidthConstraint = [_deckStack.widthAnchor constraintEqualToConstant:0];
    _deckContentWidthConstraint.priority = UILayoutPriorityRequired;
    _deckBottom = [_deckStack.bottomAnchor constraintEqualToAnchor:_finderConsoleSurface.bottomAnchor constant:-PPSpaceBase];
    [NSLayoutConstraint activateConstraints:@[
        [_finderConsoleSurface.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_finderConsoleSurface.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_finderConsoleSurface.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_finderConsoleSurface.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [_headerTransition.topAnchor constraintEqualToAnchor:_finderConsoleSurface.topAnchor],
        [_headerTransition.leadingAnchor constraintEqualToAnchor:_finderConsoleSurface.leadingAnchor],
        [_headerTransition.trailingAnchor constraintEqualToAnchor:_finderConsoleSurface.trailingAnchor],
        [_headerTransition.bottomAnchor constraintEqualToAnchor:_sectionRail.topAnchor],
        [sheet.topAnchor constraintEqualToAnchor:_headerTransition.bottomAnchor],
        [sheet.leadingAnchor constraintEqualToAnchor:_finderConsoleSurface.leadingAnchor],
        [sheet.trailingAnchor constraintEqualToAnchor:_finderConsoleSurface.trailingAnchor],
        [sheet.bottomAnchor constraintEqualToAnchor:_finderConsoleSurface.bottomAnchor],
        [_deckStack.topAnchor constraintEqualToAnchor:_finderConsoleSurface.topAnchor],
        [_deckStack.centerXAnchor constraintEqualToAnchor:_finderConsoleSurface.centerXAnchor],
        _deckContentWidthConstraint,
        _deckBottom
    ]];

    [_finderStack addArrangedSubview:_intro];
    _searchSurface = [[UIView alloc] init];
    PPApplyContinuousCorners(_searchSurface, PPCornerMedium);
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
        [_searchSurface.heightAnchor constraintGreaterThanOrEqualToConstant:50.0],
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
    _kindButton.showsMenuAsPrimaryAction = NO;
    _filterButton.showsMenuAsPrimaryAction = NO;
    _kindChevron = PPCareAttachDisclosureChevron(_kindButton);
    _filterChevron = PPCareAttachDisclosureChevron(_filterButton);
    _scopeStack = [[UIStackView alloc] initWithArrangedSubviews:@[_kindButton, _filterButton]];
    _scopeStack.spacing = PPSpaceSM;
    _scopeStack.distribution = UIStackViewDistributionFillEqually;
    _inlineRefresh = [[UIStackView alloc] init];
    _inlineRefresh.alignment = UIStackViewAlignmentCenter;
    _inlineRefresh.hidden = YES;
    NSLayoutConstraint *refreshWidth = [_inlineRefresh.widthAnchor constraintEqualToConstant:PPTouchTargetMin];
    refreshWidth.priority = 999;
    refreshWidth.active = YES;
    _filterRow = [[UIStackView alloc] initWithArrangedSubviews:@[_scopeStack, _inlineRefresh]];
    _filterRow.accessibilityIdentifier = @"petCare.filterRow";
    _filterRow.spacing = PPSpaceXS;
    _filterRow.alignment = UIStackViewAlignmentCenter;
    [_finderStack addArrangedSubview:_filterRow];

    _consoleDivider = [[UIView alloc] init];
    _consoleDivider.translatesAutoresizingMaskIntoConstraints = NO;
    _consoleDivider.isAccessibilityElement = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_consoleDivider.heightAnchor constraintEqualToConstant:0.5]
    ]];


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
    _resultStack.layoutMarginsRelativeArrangement = YES;
    _resultStack.layoutMargins = UIEdgeInsetsMake(2.0, 0.0, 0.0, 0.0);
    [_finderStack addArrangedSubview:_consoleDivider];
    [_finderStack addArrangedSubview:_resultStack];
    _resultsStatusView = [[UIStackView alloc] init];
    _resultsStatusView.axis = UILayoutConstraintAxisVertical;
    _resultsStatusView.insetsLayoutMarginsFromSafeArea = NO;
    _resultsStatusView.layoutMarginsRelativeArrangement = YES;
    _resultsStatusView.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(PPSpaceXS, 0, 0, 0);
    _retainedLabel = PPCareLabel();
    [_resultsStatusView addArrangedSubview:_retainedLabel];

    _stateSurface = [[UIView alloc] init];
    PPApplyContinuousCorners(_stateSurface, PPCornerCard);
    _stateSurface.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    _stateStack = [[UIStackView alloc] init];
    _stateStack.translatesAutoresizingMaskIntoConstraints = NO;
    _stateStack.axis = UILayoutConstraintAxisVertical;
    _stateStack.spacing = 10.0;
    [_stateSurface addSubview:_stateStack];
    NSLayoutConstraint *stateBottom = [_stateStack.bottomAnchor constraintEqualToAnchor:_stateSurface.bottomAnchor constant:-PPSpaceMD];
    stateBottom.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        [_stateStack.topAnchor constraintEqualToAnchor:_stateSurface.topAnchor constant:PPSpaceMD],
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
        [_stateIcon.centerXAnchor constraintEqualToAnchor:iconLine.centerXAnchor],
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
    [_resultsStatusView addArrangedSubview:_stateSurface];
    _alternateButton = PPCareButton(@"petCare.otherSection");
    [_stateStack addArrangedSubview:_alternateButton];
    return self;
}

- (void)installDeckBackButton:(UIButton *)back cartButton:(UIButton *)cart title:(NSString *)title
{
    if (!_navigationRow) {
        _navigationTitle = PPCareLabel();
        _navigationTitle.textAlignment = NSTextAlignmentCenter;
        _navigationTitle.accessibilityTraits = UIAccessibilityTraitHeader;
        _navigationRow = [[UIStackView alloc] initWithArrangedSubviews:@[back, _navigationTitle, cart]];
        _navigationRow.accessibilityIdentifier = @"petCare.navigationRow";
        _navigationRow.axis = UILayoutConstraintAxisHorizontal;
        _navigationRow.alignment = UIStackViewAlignmentCenter;
        _navigationRow.spacing = PPSpaceSM;
        [_deckStack insertArrangedSubview:_navigationRow atIndex:0];
    }
    UIButton *existingBack = (UIButton *)_navigationRow.arrangedSubviews.firstObject;
    [existingBack setImage:[back imageForState:UIControlStateNormal] forState:UIControlStateNormal];
    existingBack.accessibilityLabel = back.accessibilityLabel;
    existingBack.hidden = back.hidden;
    _navigationTitle.text = title;
    _navigationTitle.font = PPCareFont(19.0, UIFontTextStyleHeadline, YES, self.traitCollection);
    _navigationTitle.textColor = PPPetCareTextColor();
    [self setNeedsLayout];
}

// Keep the same controls and targets while moving the medicine heading above
// the section selector. The search field stays mounted throughout filtering.
- (void)pp_arrangeCompanions:(BOOL)medicines accessibility:(BOOL)accessibility
{
    if (medicines && _intro.superview != _deckStack) {
        [_intro removeFromSuperview];
        [_deckStack insertArrangedSubview:_intro atIndex:[_deckStack.arrangedSubviews indexOfObject:_sectionRail]];
        [_deckStack setCustomSpacing:PPStitchedHero.seamBottomInset afterView:_intro];
    } else if (!medicines && _intro.superview != _finderStack) {
        [_intro removeFromSuperview];
        [_finderStack insertArrangedSubview:_intro atIndex:0];
    }
    if (_navigationRow) {
        [_deckStack setCustomSpacing:medicines ? PPSpaceSM : PPStitchedHero.bottomPadding
                          afterView:_navigationRow];
    }
    if (medicines) _deckTintLayer.hidden = YES;
    _careContainer.hidden = medicines || accessibility;
    _companions.hidden = !medicines || accessibility;
    // Land the illustration on the stitch. Keep the text above the thread loop.
    _intro.alignment = medicines ? UIStackViewAlignmentBottom : UIStackViewAlignmentCenter;
    _introCopy.layoutMarginsRelativeArrangement = medicines;
    CGFloat clearance = medicines ? PPStitchedHero.bottomPadding - PPStitchedHero.seamBottomInset : 0;
    _introCopy.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 0, clearance, 0);
    _deckBottom.constant = medicines ? -PPSpaceXS : -PPSpaceBase;
    _navigationRow.layoutMarginsRelativeArrangement = medicines;
    _navigationRow.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(6, 0, 0, 0);
    UIButton *back = (UIButton *)_navigationRow.arrangedSubviews.firstObject;
    back.backgroundColor = medicines ? PPPetCareCareStudioSurface() : UIColor.clearColor;
    back.layer.cornerRadius = medicines ? 22 : 0;
    if (medicines) { _resultLabel.textColor = PPPetCareTextColor(); }
    _resultDot.hidden = medicines;
    _consoleDivider.hidden = medicines;

    BOOL inlineActions = medicines && !accessibility;
    UIStackView *target = inlineActions ? _inlineRefresh : _resultActionsStack;
    if (_refreshButton.superview != target) {
        [_activity removeFromSuperview];
        [_refreshButton removeFromSuperview];
        [target addArrangedSubview:_activity];
        [target addArrangedSubview:_refreshButton];
    }
    _inlineRefresh.hidden = !inlineActions || (_refreshButton.hidden && !_loading);
    _resultActionsStack.hidden = inlineActions && _resetFiltersButton.hidden;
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
        _resultActionsStack.hidden = !showReset && _refreshButton.superview == _inlineRefresh;
        [self setNeedsLayout];
    }
}

- (void)pp_updateSearchWellAppearanceAnimated:(BOOL)animated
{
    BOOL highContrast = (self.traitCollection.accessibilityContrast == UIAccessibilityContrastHigh);
    BOOL hasQuery = [_searchField.text ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
    BOOL active = _searchFocused || hasQuery;

    BOOL medicine = _selectedSection == PPPetCareInitialSectionMedicines;
    UIColor *wellBackground = medicine ? PPPetCareDynamicHex(246, 244, 245, 1, 44, 37, 40, 1) : PPPetCareCareStudioSurface();
    UIColor *borderColor = _searchFocused
        ? (highContrast ? PPPetCareDarkAccentColor() : PPPetCareAccentColor())
        : [PPPetCareCoolBorderColor() colorWithAlphaComponent:0.62];
    CGFloat borderWidth = _searchFocused ? (highContrast ? 2.0 : 1.0) : (highContrast ? 1.5 : 0.5);
    if (medicine && !_searchFocused && !highContrast) { borderWidth = 0; }
    UIColor *iconTint = active ? PPPetCareDarkAccentTextColor() : (medicine ? PPPetCareSecondaryTextColor() : PPPetCareAccentColor());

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
    config.background.backgroundColor = selected ? PPPetCareActiveChipBackgroundColor() : UIColor.clearColor;
    config.background.strokeColor = selected ? PPPetCareActiveChipBorderColor()
        : [PPPetCareCoolBorderColor() colorWithAlphaComponent:0.58];
    config.background.strokeWidth = selected ? strokeWidth : 0;
    config.background.cornerRadius = PPCornerMedium;
    config.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceSM, PPSpaceMD, PPSpaceSM, 28.0);
    config.imagePadding = 6.0;
    config.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:UIImageSymbolWeightMedium];
    config.subtitle = button == _kindButton ? kLang(@"pet_care_kind_filter") : kLang(@"pet_care_filter_by");
    UIFont *caption = PPCareFont(11.0, UIFontTextStyleCaption2, NO, self.traitCollection);
    config.subtitleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
        NSMutableDictionary *result = [attributes mutableCopy];
        result[NSFontAttributeName] = caption;
        result[NSForegroundColorAttributeName] = PPPetCareSecondaryTextColor();
        return result;
    };
    if (_selectedSection == PPPetCareInitialSectionMedicines) {
        config.subtitle = nil;
        config.baseForegroundColor = PPPetCareDarkAccentTextColor();
        config.contentInsets = NSDirectionalEdgeInsetsMake(6, 4, 6, 26);
        UIFont *font = PPCareFont(15, UIFontTextStyleCallout, YES, self.traitCollection);
        config.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
            NSMutableDictionary *result = [attributes mutableCopy];
            result[NSFontAttributeName] = font;
            return result;
        };
    }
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
    _deckStack.semanticContentAttribute = self.semanticContentAttribute;
    _intro.semanticContentAttribute = self.semanticContentAttribute;
    _resultsStatusView.semanticContentAttribute = self.semanticContentAttribute;
    if (_headerTransition.semanticContentAttribute != self.semanticContentAttribute) {
        _headerTransition.semanticContentAttribute = self.semanticContentAttribute;
        [_headerTransition setNeedsDisplay];
    }
    _filterRow.semanticContentAttribute = self.semanticContentAttribute;
    _navigationRow.semanticContentAttribute = self.semanticContentAttribute;
    [self pp_updateCareAtlasMarkForSection:section animated:NO];
    _title.text = kLang(medicines ? @"pet_care_medicine_title" : (clinics ? @"pet_care_clinics_title" : @"pet_care_vets_title"));
    _subtitle.text = kLang(medicines ? @"pet_care_discovery_medicines" : (clinics ? @"pet_care_discovery_clinics" : @"pet_care_discovery_vets"));
    _navigationTitle.font = PPCareFont(19.0, UIFontTextStyleHeadline, YES, self.traitCollection);
    _navigationTitle.textColor = PPPetCareTextColor();
    _title.font = PPCareFont(medicines ? 25.0 : 23.0, UIFontTextStyleTitle2, YES, self.traitCollection);
    _subtitle.font = PPCareFont(PPFontSubheadline, UIFontTextStyleSubheadline, NO, self.traitCollection);
    _resultLabel.font = PPCareFont(medicines ? 18 : PPFontFootnote, medicines ? UIFontTextStyleHeadline : UIFontTextStyleFootnote, YES, self.traitCollection);
    _retainedLabel.font = PPCareFont(PPFontFootnote, UIFontTextStyleFootnote, NO, self.traitCollection);
    _stateTitle.font = PPCareFont(PPFontHeadline, UIFontTextStyleTitle2, YES, self.traitCollection);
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

    BOOL highContrast = (self.traitCollection.accessibilityContrast == UIAccessibilityContrastHigh);
    _finderConsoleSurface.backgroundColor = medicines ? PPPetCareCompanionMint() : PPPetCareSurfaceColor();
    _sectionRail.backgroundColor = UIColor.clearColor;
    _sectionBaseline.backgroundColor = [PPPetCareCoolBorderColor() colorWithAlphaComponent:0.42];
    _sectionIndicator.backgroundColor = PPPetCareDarkAccentColor();
    _consoleDivider.backgroundColor = [PPPetCareCoolBorderColor() colorWithAlphaComponent:0.58];
    [_finderConsoleSurface pp_setBorderColor:PPPetCareCoolBorderColor()];
    _finderConsoleSurface.layer.borderWidth = 0.0;
    _finderConsoleSurface.layer.shadowOpacity = 0.0;
    _finderConsoleSurface.layer.shadowRadius = 0.0;
    _finderConsoleSurface.layer.shadowOffset = CGSizeZero;
    PPPetCareApplyDeckTintLayer(_deckTintLayer, self.traitCollection);
    _deckTintLayer.frame = _finderConsoleSurface.bounds;

    [self pp_updateSearchWellAppearanceAnimated:NO];
    _stateSurface.backgroundColor = PPPetCareCareStudioSurface();
    [_stateSurface pp_setBorderColor:PPPetCareCoolBorderColor()];
    _stateSurface.layer.borderWidth = highContrast ? 1.5 : 0.5;
    _stateSurface.layer.cornerRadius = 24.0;
    _stateTitle.textAlignment = [Language alignmentForCurrentLanguage];
    _stateMessage.textAlignment = [Language alignmentForCurrentLanguage];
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
        configuration.baseForegroundColor = selected ? PPPetCareDarkAccentTextColor() : PPPetCareSecondaryTextColor();
        configuration.background.backgroundColor = accessibility && selected
            ? PPPetCareActiveChipBackgroundColor() : UIColor.clearColor;
        configuration.background.strokeColor = accessibility && selected
            ? PPPetCareActiveChipBorderColor() : UIColor.clearColor;
        configuration.background.strokeWidth = accessibility && selected && highContrast ? 1.5 : 0.0;
        configuration.background.cornerRadius = PPCornerMedium;
        configuration.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
        if (medicines) {
            UIFont *tabFont = PPCareFont(15, UIFontTextStyleCallout, selected, self.traitCollection);
            configuration.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
                NSMutableDictionary *text = [attributes mutableCopy];
                text[NSFontAttributeName] = tabFont;
                return text;
            };
        }
        configuration.imagePlacement = NSDirectionalRectEdgeLeading;
        configuration.titleAlignment = accessibility ? UIButtonConfigurationTitleAlignmentLeading : UIButtonConfigurationTitleAlignmentCenter;
        configuration.imagePadding = PPSpaceXS;
        configuration.contentInsets = medicines ? NSDirectionalEdgeInsetsMake(6, 2, 6, 2)
            : NSDirectionalEdgeInsetsMake(PPSpaceSM, PPSpaceMD, PPSpaceSM, PPSpaceMD);
        button.configuration = configuration;
        button.contentHorizontalAlignment = accessibility ? UIControlContentHorizontalAlignmentLeading : UIControlContentHorizontalAlignmentCenter;
        button.titleLabel.textAlignment = accessibility ? [Language alignmentForCurrentLanguage] : NSTextAlignmentCenter;
        button.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
        button.selected = selected;
    }
    CGFloat chipStrokeWidth = highContrast ? 1.5 : 0.5;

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
                        title:filterActive ? filterName : kLang(medicines ? @"care_filter" : @"pet_care_filter_all")
                       symbol:filterActive ? @"line.3.horizontal.decrease.circle.fill" : @"slider.horizontal.3"
                     selected:filterActive
                  strokeWidth:chipStrokeWidth];

    _kindButton.accessibilityLabel = kLang(@"pet_care_kind_filter");
    _kindButton.accessibilityValue = kindActive ? kindName : kLang(@"pet_care_all_pets");
    _filterButton.accessibilityLabel = kLang(@"pet_care_filter_by");
    _filterButton.accessibilityValue = filterActive ? filterName : kLang(@"pet_care_filter_all");

    [self styleButton:_resetFiltersButton title:kLang(@"Reset") symbol:@"xmark" selected:YES filled:NO];
    UIButtonConfiguration *resetConfig = _resetFiltersButton.configuration;
    resetConfig.baseForegroundColor = PPPetCareActiveChipTextColor();
    resetConfig.background.backgroundColor = UIColor.clearColor;
    resetConfig.background.strokeColor = PPPetCareActiveChipBorderColor();
    resetConfig.background.strokeWidth = 0.0;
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
    refreshConfig.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    refreshConfig.background.cornerRadius = 14.0;
    refreshConfig.background.backgroundColor = UIColor.clearColor;
    refreshConfig.background.strokeColor = PPPetCareCoolBorderColor();
    refreshConfig.background.strokeWidth = 0.0;
    refreshConfig.contentInsets = NSDirectionalEdgeInsetsMake(10.0, 10.0, 10.0, 10.0);
    _refreshButton.configuration = refreshConfig;
    _activity.color = PPPetCareAccentColor();
    _resultDot.backgroundColor = loading ? PPPetCareAccentColor() : (count > 0 ? PPPetCareAccentColor() : [PPPetCareSecondaryTextColor() colorWithAlphaComponent:0.45]);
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
    alternateConfig.background.backgroundColor = UIColor.clearColor;
    alternateConfig.background.strokeColor = PPPetCareBorderColor();
    alternateConfig.background.strokeWidth = 0.0;
    alternateConfig.background.cornerRadius = PPCornerSmall;
    _alternateButton.configuration = alternateConfig;
    _primaryButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
    _alternateButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
    // Avoid duplicating the same retry action in the result header and empty panel.
    _refreshButton.hidden = loading || showsState;
    [self pp_arrangeCompanions:medicines accessibility:accessibility];
    [self setNeedsLayout];
    [self pp_updateSectionIndicatorAnimated:changedSection && animated];
}

- (void)pp_updateContentWidthForWidth:(CGFloat)width
{
    if (width <= 0.0) return;
    CGFloat contentWidth = MIN(920.0, MAX(1.0, width - 2.0 * PPSpaceBase));
    BOOL medicine = _selectedSection == PPPetCareInitialSectionMedicines;
    CGFloat artworkWidth = MIN(188, floor(contentWidth * 0.42));
    if (fabs(_artWidth.constant - artworkWidth) > 0.5) { _artWidth.constant = artworkWidth; }
    BOOL largeText = UIContentSizeCategoryCompareToCategory(self.traitCollection.preferredContentSizeCategory,
                                                          UIContentSizeCategoryExtraExtraLarge) != NSOrderedAscending;
    BOOL stackFilters = contentWidth < 320.0 || (medicine && largeText) ||
        UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    _scopeStack.axis = stackFilters ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _scopeStack.distribution = stackFilters ? UIStackViewDistributionFill : UIStackViewDistributionFillEqually;

    // Full-bleed surface; max-width content keeps iPad layouts composed while
    // retaining a compact, intentional 16pt control inset on iPhone.
    if (!_deckContentWidthConstraint.active || fabs(_deckContentWidthConstraint.constant - contentWidth) > 0.01) {
        _deckContentWidthConstraint.constant = contentWidth;
        _deckContentWidthConstraint.active = YES;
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

- (CGFloat)resultsStatusHeightForWidth:(CGFloat)width
{
    if (width <= 0 || (_stateSurface.hidden && _retainedLabel.hidden)) return 0;
    return ceil([_resultsStatusView systemLayoutSizeFittingSize:CGSizeMake(width, 0)
                                 withHorizontalFittingPriority:UILayoutPriorityRequired
                                       verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height);
}

- (void)updateIllustrationForPullDistance:(CGFloat)pull
{
    // Pull feedback belongs to the artwork. The controls and the stitched edge stay fixed.
    if (pull <= 0 && CGAffineTransformIsIdentity(_companions.transform)) return;
    CGFloat motion = _companions.hidden || UIAccessibilityIsReduceMotionEnabled() ? 0 : MAX(0, pull);
    // Grow uniformly from the bottom edge, leaving clearance between the art and text.
    CGFloat height = CGRectGetHeight(_companions.bounds);
    CGFloat growth = MIN(MIN(0.08, motion / 800.0), PPSpaceSM / MAX(1.0, height));
    CGFloat lift = height * growth * 0.5;
    _companions.transform = CGAffineTransformMake(1 + growth, 0, 0, 1 + growth, 0, -lift);
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    [_finderConsoleSurface pp_resolveLayerColors];
    [_searchSurface pp_resolveLayerColors];
    if (_hasConfiguration) {
        _deckTintLayer.startPoint = CGPointMake(Language.isRTL ? 1.0 : 0.0, 0.5);
        _deckTintLayer.endPoint = CGPointMake(Language.isRTL ? 0.0 : 1.0, 0.5);
    }
    if (_hasConfiguration) {
        [self configureForSection:_selectedSection kindName:_kindName filterName:_filterName count:_count state:_state loading:_loading animated:NO];
    }
}

#pragma mark - Layout & Lifecycle

- (void)layoutSubviews
{
    [self pp_updateContentWidthForWidth:CGRectGetWidth(self.bounds)];
    [super layoutSubviews];
    _deckTintLayer.frame = _finderConsoleSurface.bounds;
    [self pp_updateSectionIndicatorAnimated:NO];
}

- (void)pp_updateSectionIndicatorAnimated:(BOOL)animated
{
    BOOL accessibility = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    _sectionIndicator.hidden = accessibility;
    if (accessibility) return;

    UIButton *selected = _selectedSection == PPPetCareInitialSectionMedicines ? _medicineButton :
        (_selectedSection == PPPetCareInitialSectionClinics ? _clinicsButton : _vetsButton);
    CGRect target = [selected convertRect:selected.bounds toView:_sectionRail];
    if (CGRectIsEmpty(target)) return;
    CGFloat indicatorWidth = MIN(120.0, MAX(42.0, target.size.width * 0.58));
    target.origin.x += (target.size.width - indicatorWidth) * 0.5;
    target.size.width = indicatorWidth;
    target.origin.y = MAX(0.0, CGRectGetHeight(_sectionRail.bounds) - 3.0);
    target.size.height = 3.0;
    if (CGRectEqualToRect(_sectionIndicator.frame, target)) return;
    void (^update)(void) = ^{ self->_sectionIndicator.frame = target; };
    if (animated && self.window && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.24 delay:0.0
            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
            animations:update completion:nil];
    } else {
        [UIView performWithoutAnimation:update];
    }
}

- (void)pp_updateCareAtlasMarkForSection:(PPPetCareInitialSection)section animated:(BOOL)animated
{
    NSString *symbol = section == PPPetCareInitialSectionMedicines ? @"pills.fill" :
        (section == PPPetCareInitialSectionClinics ? @"cross.case.fill" : @"stethoscope");
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:29.0 weight:UIImageSymbolWeightMedium];
    UIImage *image = [UIImage systemImageNamed:symbol withConfiguration:config];
    void (^change)(void) = ^{ self->_careMark.image = image; };
    if (animated && self.window && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView transitionWithView:_careMark duration:0.18 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:change completion:nil];
    } else {
        change();
    }
}

- (void)resumeCareAnimationIfNeeded
{
    // Compatibility lifecycle hook; Care Atlas has no continuously running animation.
}

- (UIImageView *)careMark
{
    return _careMark;
}

- (LOTAnimationView *)careLottieView
{
    return nil;
}

- (UIView *)careContainer
{
    return _careContainer;
}

@end
