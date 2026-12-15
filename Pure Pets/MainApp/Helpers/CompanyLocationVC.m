//
//  CompanyLocationVC.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 13/07/2025.
//

#import "CompanyLocationVC.h"
#import "UIViewController+PPBottomSurface.h"
#import "PPAlertHelper.h"
#import "PPDesignTokens.h"
#import <CoreLocation/CoreLocation.h>
#import <GoogleMaps/GoogleMaps.h>

static CLLocationCoordinate2D const kPPCompanyCoordinate = {25.168900, 51.608612};
static NSString * const kPPCompanyPhoneNumber = @"+97459997720";
static CGFloat const kPPLocationButtonCornerRadius = PPCornerMedium;

static inline UIColor *PPLocationAccentColor(void)
{
    return GM.appPrimaryColor ?: [UIColor colorWithRed:0.89 green:0.12 blue:0.36 alpha:1.0];
}

static inline UIColor *PPLocationSurfaceColor(void)
{
    return [UIColor ppSurface];
}

static inline UIColor *PPLocationPrimaryTextColor(void)
{
    return GM.PrimaryTextColor;
}

static inline UIColor *PPLocationSecondaryTextColor(void)
{
    return GM.SecondaryTextColor;
}

static inline UIFont *PPLocationScaledFont(UIFont *font, UIFontTextStyle textStyle)
{
    if (!font) {
        return nil;
    }
    if (@available(iOS 11.0, *)) {
        return [[UIFontMetrics metricsForTextStyle:textStyle] scaledFontForFont:font];
    }
    return font;
}

static inline void PPLocationApplyCornerRadius(UIView *view, CGFloat radius)
{
    if (!view) {
        return;
    }

    view.layer.cornerRadius = radius;
    if (@available(iOS 13.0, *)) {
        view.layer.cornerCurve = kCACornerCurveContinuous;
    }
    if (@available(iOS 15.0, *)) {
        if ([view isKindOfClass:UIButton.class]) {
            UIButton *button = (UIButton *)view;
            UIButtonConfiguration *configuration = button.configuration;
            if (configuration) {
                configuration.background.cornerRadius = radius;
                configuration.cornerStyle = UIButtonConfigurationCornerStyleFixed;
                button.configuration = configuration;
            }
        }
    }
}

@interface CompanyLocationVC () <CLLocationManagerDelegate, UIGestureRecognizerDelegate>

@property (nonatomic, strong) GMSMapView *mapView;
@property (nonatomic, strong) CLLocationManager *locationManager;
@property (nonatomic, assign) CLLocationCoordinate2D companyLocation;
@property (nonatomic, strong) GMSMarker *companyMarker;
@property (nonatomic, strong) GMSPolyline *activePolyline;
@property (nonatomic, strong) GMSPolyline *routeGlowPolyline;

@property (nonatomic, strong) UIButton *floatingBackButton;
@property (nonatomic, assign) BOOL previousNavigationBarHidden;

@property (nonatomic, strong) UIView *sheetView;
@property (nonatomic, strong) UILabel *sheetTitleLabel;
@property (nonatomic, strong) UILabel *sheetSubtitleLabel;
@property (nonatomic, strong) UILabel *routeStatusTitleLabel;
@property (nonatomic, strong) UILabel *routeStatusValueLabel;
@property (nonatomic, strong) UIView *routeStatusView;
@property (nonatomic, strong) UIScrollView *sheetScrollView;
@property (nonatomic, strong) UIStackView *sheetBodyStack;
@property (nonatomic, strong) UIStackView *contactActionsRow;
@property (nonatomic, strong) UIStackView *directionsRow;
@property (nonatomic, strong) NSLayoutConstraint *directionsWidthRatio;
@property (nonatomic, strong) NSLayoutConstraint *sheetMaximumHeight;
@property (nonatomic, strong) UIViewPropertyAnimator *entranceAnimator;
@property (nonatomic, copy) NSArray<NSLayoutConstraint *> *footerPinnedConstraints;
@property (nonatomic, strong) NSLayoutConstraint *scrollBottomConstraint;
@property (nonatomic, assign) BOOL footerScrolls;

@property (nonatomic, strong) UIButton *openMapsButton;
@property (nonatomic, strong) UIButton *previewRouteButton;
@property (nonatomic, strong) UIButton *recenterButton;
@property (nonatomic, strong) UIButton *callButton;
@property (nonatomic, strong) UIButton *supportButton;
@property (nonatomic, strong) UIButton *shareButton;

@property (nonatomic, strong) NSArray<UIView *> *heroEntranceViews;
@property (nonatomic, strong) NSArray<UIView *> *sheetEntranceViews;
@property (nonatomic, strong) UIView *markerView;
@property (nonatomic, strong) UIView *markerCalloutView;
@property (nonatomic, strong) UILabel *markerEyebrowLabel;
@property (nonatomic, strong) UILabel *markerTitleLabel;

@property (nonatomic, assign) BOOL isLoadingRoute;
@property (nonatomic, assign) BOOL didPrepareEntrance;
@property (nonatomic, assign) BOOL didRunEntrance;

@end

@implementation CompanyLocationVC

#pragma mark - Lifecycle

- (void)viewDidLoad
{
    [super viewDidLoad];

    self.companyLocation = kPPCompanyCoordinate;
    self.view.backgroundColor = PPLocationSurfaceColor();
    self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];

    [self pp_setupMap];
    [self pp_setupFloatingBackButton];
    [self pp_setupBottomSheet];
    [self pp_updateLocalizedCopy];
    [self pp_registerButtonFeedback];
    [self setupLocationManager];
    [self pp_setRouteStatusTitleKey:@"company_location_ready_title"
                      detailTextKey:@"company_location_eta_placeholder"
                      detailOverride:nil
                         accentTint:[PPLocationAccentColor() colorWithAlphaComponent:0.14]];
    [self pp_refreshActionAvailability];
    [self pp_prepareEntranceStateIfNeeded];
    [self pp_setupGestureRecognizers];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];

    if (self.navigationController) {
        self.previousNavigationBarHidden = self.navigationController.isNavigationBarHidden;
        [self.navigationController setNavigationBarHidden:YES animated:animated];
    }

    [self pp_updateNavigationChrome];
    [self pp_applyBottomSurfaceAnimated:animated];
    [self pp_prepareEntranceStateIfNeeded];
    [self pp_startLocationUpdatesIfNeeded];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self pp_applyBottomSurfaceAnimated:animated];
    [self pp_runEntranceIfNeeded];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [self pp_settleEntrance];

    if (self.navigationController && !self.previousNavigationBarHidden) {
        [self.navigationController setNavigationBarHidden:NO animated:animated];
    }

    BOOL leavingScreen = self.isMovingFromParentViewController ||
    self.isBeingDismissed ||
    self.navigationController.isBeingDismissed;
    if (leavingScreen) {
        [self.locationManager stopUpdatingLocation];
    }
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self pp_updateAdaptiveLayout];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    self.sheetView.layer.shadowPath =
        [UIBezierPath bezierPathWithRoundedRect:self.sheetView.bounds cornerRadius:PPCornerCard].CGPath;
    CGFloat topInset = self.view.safeAreaInsets.top + PPButtonHeightLG + PPSpaceBase;
    CGFloat sheetTop = self.sheetView.center.y - CGRectGetHeight(self.sheetView.bounds) * 0.5;
    CGFloat obscuredHeight = CGRectGetHeight(self.view.bounds) - sheetTop;
    // Keep Google attribution and the destination above the card and map tools.
    CGFloat bottomInset = MIN(obscuredHeight + PPButtonHeightMD + PPSpaceXL,
                              MAX(0, CGRectGetHeight(self.view.bounds) - topInset - 80));
    UIEdgeInsets padding = UIEdgeInsetsMake(topInset, PPSpaceBase, bottomInset, PPSpaceBase);
    if (!UIEdgeInsetsEqualToEdgeInsets(self.mapView.padding, padding)) {
        self.mapView.padding = padding;
    }
}

#pragma mark - Setup

- (void)pp_setupMap
{
    GMSCameraPosition *camera = [GMSCameraPosition cameraWithLatitude:self.companyLocation.latitude
                                                            longitude:self.companyLocation.longitude
                                                                 zoom:15.7];

    self.mapView = [GMSMapView mapWithFrame:CGRectZero camera:camera];
    self.mapView.translatesAutoresizingMaskIntoConstraints = NO;
    self.mapView.myLocationEnabled = YES;
    self.mapView.settings.compassButton = NO;
    self.mapView.settings.indoorPicker = NO;
    self.mapView.settings.myLocationButton = NO;
    self.mapView.settings.rotateGestures = YES;
    self.mapView.settings.tiltGestures = YES;
    self.mapView.settings.scrollGestures = YES;
    self.mapView.settings.zoomGestures = YES;
    [self pp_applyPremiumMapStyle];
    [self.view addSubview:self.mapView];

    [NSLayoutConstraint activateConstraints:@[
        [self.mapView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.mapView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.mapView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.mapView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];

    self.companyMarker = [[GMSMarker alloc] init];
    self.companyMarker.position = self.companyLocation;
    self.companyMarker.title = @"Pure Pets";
    self.companyMarker.iconView = [self pp_makeMarkerView];
    self.companyMarker.groundAnchor = CGPointMake(0.5, 0.91);
    self.companyMarker.zIndex = 12;
    self.companyMarker.tracksViewChanges = YES;
    self.companyMarker.appearAnimation = kGMSMarkerAnimationPop;
    self.companyMarker.map = self.mapView;
}

- (void)pp_applyPremiumMapStyle
{
    NSString *styleJSON =
    @"["
    "{\"featureType\":\"all\",\"elementType\":\"geometry\",\"stylers\":[{\"saturation\":-18},{\"lightness\":8}]},"
    "{\"featureType\":\"all\",\"elementType\":\"labels.text.fill\",\"stylers\":[{\"color\":\"#5f6875\"}]},"
    "{\"featureType\":\"all\",\"elementType\":\"labels.text.stroke\",\"stylers\":[{\"color\":\"#f8f5ef\"},{\"weight\":2}]},"
    "{\"featureType\":\"poi\",\"elementType\":\"labels.icon\",\"stylers\":[{\"saturation\":-18},{\"lightness\":8}]},"
    "{\"featureType\":\"poi.business\",\"stylers\":[{\"visibility\":\"simplified\"}]},"
    "{\"featureType\":\"road\",\"elementType\":\"geometry\",\"stylers\":[{\"color\":\"#dce4ed\"}]},"
    "{\"featureType\":\"road.arterial\",\"elementType\":\"geometry\",\"stylers\":[{\"color\":\"#cdd9e6\"}]},"
    "{\"featureType\":\"water\",\"elementType\":\"geometry\",\"stylers\":[{\"color\":\"#8fdbe7\"},{\"saturation\":-8},{\"lightness\":4}]}"
    @"]";
    if (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
        styleJSON = @"["
        "{\"elementType\":\"geometry\",\"stylers\":[{\"color\":\"#21191c\"}]},"
        "{\"elementType\":\"labels.text.fill\",\"stylers\":[{\"color\":\"#c2b4b9\"}]},"
        "{\"elementType\":\"labels.text.stroke\",\"stylers\":[{\"color\":\"#171214\"}]},"
        "{\"featureType\":\"road\",\"elementType\":\"geometry\",\"stylers\":[{\"color\":\"#3b2d32\"}]},"
        "{\"featureType\":\"water\",\"elementType\":\"geometry\",\"stylers\":[{\"color\":\"#163640\"}]}"
        @"]";
    }
    NSError *styleError = nil;
    GMSMapStyle *style = [GMSMapStyle styleWithJSONString:styleJSON error:&styleError];
    if (style) {
        self.mapView.mapStyle = style;
    } else if (styleError) {
        NSLog(@"[CompanyLocationVC] map style failed: %@", styleError.localizedDescription ?: @"Unknown error");
    }
}

- (void)pp_setupFloatingBackButton
{
    NSString *symbolName = (self.presentingViewController != nil) ? @"xmark" : PPChevronName;
    self.floatingBackButton = [self pp_ButtonWithSystemName:symbolName action:@selector(pp_handleDismissOrBack)];

    [self.view addSubview:self.floatingBackButton];

    [NSLayoutConstraint activateConstraints:@[
        [self.floatingBackButton.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12.0],
        [self.floatingBackButton.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:16.0],
        [self.floatingBackButton.widthAnchor constraintEqualToConstant:PPTouchTargetMin],
        [self.floatingBackButton.heightAnchor constraintEqualToConstant:PPTouchTargetMin]
    ]];

    [self.view bringSubviewToFront:self.floatingBackButton];
}

- (void)pp_setupBottomSheet
{
    self.sheetView = [[UIView alloc] init];
    self.sheetView.translatesAutoresizingMaskIntoConstraints = NO;
    self.sheetView.backgroundColor = PPLocationSurfaceColor();
    PPLocationApplyCornerRadius(self.sheetView, PPCornerCard);
    self.sheetView.layer.shadowColor = UIColor.blackColor.CGColor;
    self.sheetView.layer.shadowOpacity = PPShadowCardOpacity;
    self.sheetView.layer.shadowRadius = PPShadowCardRadius;
    self.sheetView.layer.shadowOffset = CGSizeMake(0, PPShadowCardOffsetY);
    [self.view addSubview:self.sheetView];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    NSLayoutConstraint *preferredWidth =
        [self.sheetView.widthAnchor constraintEqualToAnchor:safe.widthAnchor constant:-PPSpaceBase * 2];
    preferredWidth.priority = 999; // Keep the sheet wide when multiline text competes with the height cap.
    self.sheetMaximumHeight = [self.sheetView.heightAnchor constraintLessThanOrEqualToConstant:600];
    [NSLayoutConstraint activateConstraints:@[
        [self.sheetView.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [self.sheetView.widthAnchor constraintLessThanOrEqualToConstant:520],
        [self.sheetView.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:PPSpaceBase],
        [self.sheetView.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-PPSpaceBase],
        [self.sheetView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-PPSpaceSM],
        [self.sheetView.topAnchor constraintGreaterThanOrEqualToAnchor:safe.topAnchor constant:PPButtonHeightLG + PPSpaceBase],
        preferredWidth, self.sheetMaximumHeight
    ]];

    self.sheetScrollView = [[UIScrollView alloc] init];
    self.sheetScrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.sheetScrollView.alwaysBounceVertical = NO;
    self.sheetScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.sheetScrollView.showsHorizontalScrollIndicator = NO;
    self.sheetScrollView.accessibilityIdentifier = @"companyLocation.details";
    [self.sheetView addSubview:self.sheetScrollView];

    self.sheetBodyStack = [[UIStackView alloc] init];
    self.sheetBodyStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.sheetBodyStack.axis = UILayoutConstraintAxisVertical;
    self.sheetBodyStack.spacing = PPSpaceBase;
    self.sheetBodyStack.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [self.sheetScrollView addSubview:self.sheetBodyStack];

    self.sheetTitleLabel = [[UILabel alloc] init];
    self.sheetTitleLabel.numberOfLines = 0;
    self.sheetTitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.sheetTitleLabel.textColor = PPLocationPrimaryTextColor();
    self.sheetTitleLabel.font = PPLocationScaledFont([GM boldFontWithSize:PPFontTitle1], UIFontTextStyleTitle1);
    self.sheetTitleLabel.adjustsFontForContentSizeCategory = YES;
    self.sheetTitleLabel.accessibilityTraits |= UIAccessibilityTraitHeader;

    self.sheetSubtitleLabel = [[UILabel alloc] init];
    self.sheetSubtitleLabel.numberOfLines = 0;
    self.sheetSubtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.sheetSubtitleLabel.textColor = PPLocationSecondaryTextColor();
    self.sheetSubtitleLabel.font = PPLocationScaledFont([GM MidFontWithSize:PPFontBody], UIFontTextStyleBody);
    self.sheetSubtitleLabel.adjustsFontForContentSizeCategory = YES;
    UIStackView *identity = [[UIStackView alloc] initWithArrangedSubviews:@[self.sheetTitleLabel, self.sheetSubtitleLabel]];
    identity.axis = UILayoutConstraintAxisVertical;
    identity.spacing = PPSpaceXS;
    [self.sheetBodyStack addArrangedSubview:identity];

    self.callButton = [self pp_makeSecondaryActionButton];
    [self.callButton addTarget:self action:@selector(callCompany) forControlEvents:UIControlEventTouchUpInside];
    [self.callButton.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG].active = YES;
    [self.sheetBodyStack addArrangedSubview:self.callButton];

    self.contactActionsRow = [[UIStackView alloc] init];
    self.contactActionsRow.axis = UILayoutConstraintAxisHorizontal;
    self.contactActionsRow.spacing = PPSpaceSM;
    self.contactActionsRow.distribution = UIStackViewDistributionFillEqually;
    self.contactActionsRow.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.supportButton = [self pp_makeSecondaryActionButton];
    self.shareButton = [self pp_makeSecondaryActionButton];
    [self.supportButton addTarget:self action:@selector(openSupportChat) forControlEvents:UIControlEventTouchUpInside];
    [self.shareButton addTarget:self action:@selector(shareLocation) forControlEvents:UIControlEventTouchUpInside];
    [self.supportButton.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightMD].active = YES;
    [self.shareButton.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightMD].active = YES;
    [self.contactActionsRow addArrangedSubview:self.supportButton];
    [self.contactActionsRow addArrangedSubview:self.shareButton];
    [self.sheetBodyStack addArrangedSubview:self.contactActionsRow];

    self.routeStatusView = [self pp_makeStatusCard];
    self.routeStatusView.hidden = YES;
    [self.sheetBodyStack addArrangedSubview:self.routeStatusView];

    // The action pair stays reachable while the details scroll independently.
    self.directionsRow = [[UIStackView alloc] init];
    self.directionsRow.translatesAutoresizingMaskIntoConstraints = NO;
    self.directionsRow.axis = UILayoutConstraintAxisHorizontal;
    self.directionsRow.alignment = UIStackViewAlignmentFill;
    self.directionsRow.spacing = PPSpaceSM;
    self.directionsRow.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [self.sheetView addSubview:self.directionsRow];
    self.openMapsButton = [self pp_makePrimaryActionButton];
    self.previewRouteButton = [self pp_makeSecondaryActionButton];
    self.openMapsButton.accessibilityIdentifier = @"companyLocation.openMaps";
    self.previewRouteButton.accessibilityIdentifier = @"companyLocation.previewRoute";
    [self.openMapsButton addTarget:self action:@selector(startNavigationToCompany) forControlEvents:UIControlEventTouchUpInside];
    [self.previewRouteButton addTarget:self action:@selector(fetchAndDrawRoute) forControlEvents:UIControlEventTouchUpInside];
    [self.openMapsButton.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG].active = YES;
    [self.previewRouteButton.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG].active = YES;
    [self.directionsRow addArrangedSubview:self.openMapsButton];
    [self.directionsRow addArrangedSubview:self.previewRouteButton];
    self.directionsWidthRatio = [self.openMapsButton.widthAnchor constraintEqualToAnchor:self.previewRouteButton.widthAnchor multiplier:1.55];

    NSLayoutConstraint *bodyHeight = [self.sheetScrollView.heightAnchor constraintEqualToAnchor:self.sheetBodyStack.heightAnchor];
    bodyHeight.priority = UILayoutPriorityDefaultLow;
    [NSLayoutConstraint activateConstraints:@[
        [self.sheetScrollView.topAnchor constraintEqualToAnchor:self.sheetView.topAnchor constant:PPSpaceLG],
        [self.sheetScrollView.leadingAnchor constraintEqualToAnchor:self.sheetView.leadingAnchor constant:PPSpaceLG],
        [self.sheetScrollView.trailingAnchor constraintEqualToAnchor:self.sheetView.trailingAnchor constant:-PPSpaceLG],
        [self.sheetBodyStack.topAnchor constraintEqualToAnchor:self.sheetScrollView.contentLayoutGuide.topAnchor],
        [self.sheetBodyStack.leadingAnchor constraintEqualToAnchor:self.sheetScrollView.contentLayoutGuide.leadingAnchor],
        [self.sheetBodyStack.trailingAnchor constraintEqualToAnchor:self.sheetScrollView.contentLayoutGuide.trailingAnchor],
        [self.sheetBodyStack.bottomAnchor constraintEqualToAnchor:self.sheetScrollView.contentLayoutGuide.bottomAnchor],
        [self.sheetBodyStack.widthAnchor constraintEqualToAnchor:self.sheetScrollView.frameLayoutGuide.widthAnchor],
        [self.sheetScrollView.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin],
        bodyHeight
    ]];
    self.footerPinnedConstraints = @[
        [self.directionsRow.topAnchor constraintEqualToAnchor:self.sheetScrollView.bottomAnchor constant:PPSpaceBase],
        [self.directionsRow.leadingAnchor constraintEqualToAnchor:self.sheetScrollView.leadingAnchor],
        [self.directionsRow.trailingAnchor constraintEqualToAnchor:self.sheetScrollView.trailingAnchor],
        [self.directionsRow.bottomAnchor constraintEqualToAnchor:self.sheetView.bottomAnchor constant:-PPSpaceLG]
    ];
    [NSLayoutConstraint activateConstraints:self.footerPinnedConstraints];
    self.scrollBottomConstraint = [self.sheetScrollView.bottomAnchor constraintEqualToAnchor:self.sheetView.bottomAnchor constant:-PPSpaceLG];

    self.recenterButton = [self pp_makeSecondaryActionButton];
    self.recenterButton.backgroundColor = PPLocationSurfaceColor();
    self.recenterButton.accessibilityIdentifier = @"companyLocation.recenter";
    [self.recenterButton addTarget:self action:@selector(recenterToUserLocation) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.recenterButton];
    [NSLayoutConstraint activateConstraints:@[
        [self.recenterButton.trailingAnchor constraintEqualToAnchor:self.sheetView.trailingAnchor],
        [self.recenterButton.bottomAnchor constraintEqualToAnchor:self.sheetView.topAnchor constant:-PPSpaceMD],
        [self.recenterButton.widthAnchor constraintEqualToConstant:PPButtonHeightMD],
        [self.recenterButton.heightAnchor constraintEqualToConstant:PPButtonHeightMD]
    ]];
    self.sheetEntranceViews = @[self.sheetView, self.recenterButton];
    self.heroEntranceViews = @[];
}

- (void)pp_updateAdaptiveLayout
{
    CGRect safeFrame = self.view.safeAreaLayoutGuide.layoutFrame;
    BOOL accessibilitySize = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    BOOL narrow = CGRectGetWidth(safeFrame) < 360;
    UILayoutConstraintAxis axis = (accessibilitySize || narrow) ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    // Deactivate the horizontal width ratio before the stack switches axis.
    BOOL horizontal = axis == UILayoutConstraintAxisHorizontal;
    if (self.directionsRow.axis != axis) {
        self.directionsWidthRatio.active = NO;
        self.directionsRow.axis = axis;
    }
    if (self.directionsWidthRatio.active != horizontal) {
        self.directionsWidthRatio.active = horizontal;
    }
    self.contactActionsRow.axis = accessibilitySize ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    BOOL landscape = CGRectGetWidth(safeFrame) > CGRectGetHeight(safeFrame);
    CGFloat maximumHeight = MIN(CGRectGetHeight(safeFrame) * (landscape ? 0.84 : 0.64),
                                CGRectGetHeight(safeFrame) - PPButtonHeightLG - PPSpaceBase);
    maximumHeight = MAX(PPTouchTargetMin, maximumHeight);
    CGFloat footerWidth = MAX(1, MIN(520, CGRectGetWidth(safeFrame) - PPSpaceBase * 2) - PPSpaceLG * 2);
    CGFloat measuredFooter = [self.directionsRow systemLayoutSizeFittingSize:CGSizeMake(footerWidth, UILayoutFittingCompressedSize.height)
                                            withHorizontalFittingPriority:UILayoutPriorityRequired
                                                  verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height;
    BOOL scrollFooter = CGRectGetHeight(safeFrame) < 480 ||
        (accessibilitySize && CGRectGetHeight(safeFrame) < 700) ||
        measuredFooter + PPTouchTargetMin + PPSpaceLG * 2 + PPSpaceBase > maximumHeight;
    if (self.footerScrolls != scrollFooter) {
        self.footerScrolls = scrollFooter;
        if (scrollFooter) {
            [NSLayoutConstraint deactivateConstraints:self.footerPinnedConstraints];
            [self.directionsRow removeFromSuperview];
            [self.sheetBodyStack addArrangedSubview:self.directionsRow];
            self.scrollBottomConstraint.active = YES;
        } else {
            self.scrollBottomConstraint.active = NO;
            [self.sheetBodyStack removeArrangedSubview:self.directionsRow];
            [self.directionsRow removeFromSuperview];
            [self.sheetView addSubview:self.directionsRow];
            [NSLayoutConstraint activateConstraints:self.footerPinnedConstraints];
        }
    }
    if (fabs(self.sheetMaximumHeight.constant - maximumHeight) > 0.5) {
        self.sheetMaximumHeight.constant = maximumHeight;
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    if (self.isViewLoaded) {
        [self pp_updateLocalizedCopy];
        [self pp_updateAdaptiveLayout];
        [self pp_applyPremiumMapStyle];
        [self.view setNeedsLayout];
    }
}

- (void)setupLocationManager
{
    self.locationManager = [[CLLocationManager alloc] init];
    self.locationManager.delegate = self;
    self.locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters;
    self.locationManager.distanceFilter = 15.0;
}

#pragma mark - Localization

- (void)pp_updateLocalizedCopy
{
    self.markerEyebrowLabel.text = kLang(@"company_location_nav_title");
    self.markerTitleLabel.text = kLang(@"company_location_chip_title");
    self.companyMarker.tracksViewChanges = YES;
    self.sheetTitleLabel.text = kLang(@"companyLocate");
    self.sheetSubtitleLabel.text = kLang(@"companyAddress");
    self.sheetTitleLabel.font = PPLocationScaledFont([GM boldFontWithSize:PPFontTitle1], UIFontTextStyleTitle1);
    self.sheetSubtitleLabel.font = PPLocationScaledFont([GM MidFontWithSize:PPFontBody], UIFontTextStyleBody);
    self.routeStatusTitleLabel.font = PPLocationScaledFont([GM boldFontWithSize:PPFontCallout], UIFontTextStyleCallout);
    self.routeStatusValueLabel.font = PPLocationScaledFont([GM MidFontWithSize:PPFontSubheadline], UIFontTextStyleSubheadline);

    [self pp_configureActionButton:self.openMapsButton title:kLang(@"company_location_primary_action")
                           symbol:@"arrow.turn.up.forward" primary:YES vertical:NO];
    [self pp_configureActionButton:self.previewRouteButton title:kLang(@"company_location_preview_route")
                           symbol:@"point.topleft.down.curvedto.point.bottomright.up.fill" primary:NO vertical:NO];
    [self pp_configureActionButton:self.recenterButton title:kLang(@"company_location_recenter")
                           symbol:@"location.fill" primary:NO vertical:NO];
    [self pp_configureActionButton:self.callButton title:[PPFunc formattedPhoneNumber:kPPCompanyPhoneNumber]
                           symbol:@"phone" primary:NO vertical:NO];
    self.callButton.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    self.callButton.accessibilityLabel = kLang(@"company_location_call_accessibility");
    self.callButton.accessibilityValue = [PPFunc formattedPhoneNumber:kPPCompanyPhoneNumber];
    [self pp_configureActionButton:self.supportButton title:kLang(@"company_location_support_short")
                           symbol:@"message" primary:NO vertical:NO];
    [self pp_configureActionButton:self.shareButton title:kLang(@"company_location_share")
                           symbol:@"square.and.arrow.up" primary:NO vertical:NO];
    self.supportButton.accessibilityLabel = kLang(@"company_location_support_accessibility");
    [self pp_updateNavigationChrome];
}

#pragma mark - Location

- (BOOL)pp_locationAuthorizationAllowsUpdates:(CLAuthorizationStatus)status
{
    return status == kCLAuthorizationStatusAuthorizedWhenInUse ||
    status == kCLAuthorizationStatusAuthorizedAlways;
}

- (void)pp_handleLocationAuthorizationStatus:(CLAuthorizationStatus)status
{
    if (status == kCLAuthorizationStatusNotDetermined) {
        [self.locationManager requestWhenInUseAuthorization];
        [self pp_refreshActionAvailability];
        return;
    }

    if ([self pp_locationAuthorizationAllowsUpdates:status]) {
        [self.locationManager startUpdatingLocation];
    } else {
        [self.locationManager stopUpdatingLocation];
    }

    [self pp_refreshActionAvailability];
}

- (void)pp_startLocationUpdatesIfNeeded
{
    if (@available(iOS 14.0, *)) {
        [self pp_handleLocationAuthorizationStatus:self.locationManager.authorizationStatus];
        return;
    }

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        CLAuthorizationStatus status = [CLLocationManager authorizationStatus];
#pragma clang diagnostic pop
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) {
                return;
            }
            [strongSelf pp_handleLocationAuthorizationStatus:status];
        });
    });
}

- (void)pp_refreshActionAvailability
{
    BOOL hasCurrentLocation = self.locationManager.location != nil;
    [self pp_applyEnabledState:!self.isLoadingRoute toButton:self.previewRouteButton];
    [self pp_applyEnabledState:hasCurrentLocation toButton:self.recenterButton];
    [self pp_applyEnabledState:YES toButton:self.openMapsButton];
    [self pp_applyEnabledState:YES toButton:self.callButton];
    [self pp_applyEnabledState:YES toButton:self.supportButton];
    [self pp_applyEnabledState:YES toButton:self.shareButton];
    if (@available(iOS 15.0, *)) {
        [self.previewRouteButton setNeedsUpdateConfiguration];
    }
}

#pragma mark - CLLocationManagerDelegate

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations
{
    CLLocation *location = locations.lastObject;
    if (!location) {
        return;
    }
    [self pp_refreshActionAvailability];
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error
{
    NSLog(@"[CompanyLocationVC] location failed: %@", error.localizedDescription ?: @"Unknown error");
    [self pp_refreshActionAvailability];
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager API_AVAILABLE(ios(14.0))
{
    (void)manager;
    [self pp_startLocationUpdatesIfNeeded];
}

- (void)locationManager:(CLLocationManager *)manager didChangeAuthorizationStatus:(CLAuthorizationStatus)status
{
    (void)manager;
    [self pp_handleLocationAuthorizationStatus:status];
}

#pragma mark - Actions

- (void)callCompany
{
    NSString *phoneDigits = [[kPPCompanyPhoneNumber stringByReplacingOccurrencesOfString:@"+" withString:@""]
                             stringByReplacingOccurrencesOfString:@" " withString:@""];
    NSURL *phoneURL = [NSURL URLWithString:[NSString stringWithFormat:@"tel://%@", phoneDigits]];
    if ([[UIApplication sharedApplication] canOpenURL:phoneURL]) {
        [[UIApplication sharedApplication] openURL:phoneURL options:@{} completionHandler:nil];
        return;
    }

    [self showAlert:kLang(@"company_location_call_unavailable")];
}

- (void)openSupportChat
{
    [[ChManager sharedManager] openSupportChatFromController:self];
}

- (void)shareLocation
{
    NSString *locationURL = [NSString stringWithFormat:@"https://www.google.com/maps?q=%.6f,%.6f+(Pure+Pets)",
                             self.companyLocation.latitude,
                             self.companyLocation.longitude];
    UIActivityViewController *shareVC =
    [[UIActivityViewController alloc] initWithActivityItems:@[kLang(@"company_location_share_text"), locationURL]
                                      applicationActivities:nil];
    UIPopoverPresentationController *popover = shareVC.popoverPresentationController;
    if (popover) {
        popover.sourceView = self.shareButton ?: self.view;
        popover.sourceRect = self.shareButton ? self.shareButton.bounds : self.view.bounds;
    }
    [self presentViewController:shareVC animated:YES completion:nil];
}

- (void)recenterToUserLocation
{
    CLLocation *location = self.locationManager.location;
    if (!location) {
        [self showAlert:kLang(@"company_location_location_missing")];
        return;
    }

    GMSCameraUpdate *update = [GMSCameraUpdate setTarget:location.coordinate zoom:15.9];
    [self.mapView animateWithCameraUpdate:update];
}

- (void)fetchAndDrawRoute
{
    if (self.isLoadingRoute) { return; }
    CLLocation *userLocation = self.locationManager.location;
    if (!userLocation) {
        [self showAlert:kLang(@"company_location_route_permission")];
        return;
    }

    self.isLoadingRoute = YES;
    [self pp_refreshActionAvailability];
    [self pp_setRouteStatusTitleKey:@"company_location_calculating_title"
                      detailTextKey:@"company_location_calculating"
                      detailOverride:nil
                        accentTint:[PPLocationAccentColor() colorWithAlphaComponent:0.16]];

    NSString *apiKey = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"GMSApiKey"];
    NSString *urlString = [NSString stringWithFormat:@"https://maps.googleapis.com/maps/api/directions/json?origin=%f,%f&destination=%f,%f&mode=driving&key=%@",
                           userLocation.coordinate.latitude,
                           userLocation.coordinate.longitude,
                           self.companyLocation.latitude,
                           self.companyLocation.longitude,
                           apiKey ?: @""];
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        self.isLoadingRoute = NO;
        [self pp_refreshActionAvailability];
        [self pp_setRouteStatusTitleKey:@"company_location_route_unavailable"
                          detailTextKey:@"company_location_route_request_failed"
                          detailOverride:nil
                            accentTint:[[UIColor systemRedColor] colorWithAlphaComponent:0.14]];
        [self showAlert:kLang(@"company_location_route_request_failed")];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [[[NSURLSession sharedSession] dataTaskWithURL:url
                                 completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        (void)response;
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }

        NSError *jsonError = nil;
        id payload = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError] : nil;
        NSDictionary *json = [payload isKindOfClass:NSDictionary.class] ? payload : nil;
        NSArray *routes = [json[@"routes"] isKindOfClass:[NSArray class]] ? json[@"routes"] : @[];
        NSDictionary *route = [routes.firstObject isKindOfClass:NSDictionary.class] ? routes.firstObject : nil;
        NSArray *legs = [route[@"legs"] isKindOfClass:[NSArray class]] ? route[@"legs"] : @[];
        NSDictionary *leg = [legs.firstObject isKindOfClass:NSDictionary.class] ? legs.firstObject : nil;
        NSDictionary *overview = [route[@"overview_polyline"] isKindOfClass:NSDictionary.class] ? route[@"overview_polyline"] : nil;
        NSDictionary *routeDuration = [leg[@"duration"] isKindOfClass:NSDictionary.class] ? leg[@"duration"] : nil;
        NSString *polyline = [overview[@"points"] isKindOfClass:NSString.class] ? overview[@"points"] : nil;
        NSString *duration = [routeDuration[@"text"] isKindOfClass:NSString.class] ? routeDuration[@"text"] : nil;

        dispatch_async(dispatch_get_main_queue(), ^{
            strongSelf.isLoadingRoute = NO;
            [strongSelf pp_refreshActionAvailability];

            if (error || jsonError || !route) {
                [strongSelf pp_setRouteStatusTitleKey:@"company_location_route_unavailable"
                                        detailTextKey:@"company_location_route_unavailable"
                                        detailOverride:nil
                                          accentTint:[[UIColor systemRedColor] colorWithAlphaComponent:0.14]];
                [strongSelf showAlert:kLang(@"company_location_route_unavailable")];
                return;
            }

            NSString *detailText = duration.length > 0
            ? [NSString stringWithFormat:@"%@ %@", kLang(@"company_location_eta_prefix"), duration]
            : kLang(@"company_location_route_ready_detail");
            [strongSelf pp_setRouteStatusTitleKey:@"company_location_eta_title"
                                    detailTextKey:nil
                                    detailOverride:detailText
                                      accentTint:[PPLocationAccentColor() colorWithAlphaComponent:0.14]];

            if (polyline.length > 0) {
                [strongSelf decodeAndDrawPolyline:polyline];
            }
        });
    }] resume];
}

- (void)startNavigationToCompany
{
    NSString *nativeURLString =
    [NSString stringWithFormat:@"comgooglemaps://?daddr=%f,%f&directionsmode=driving",
     self.companyLocation.latitude,
     self.companyLocation.longitude];
    NSURL *nativeURL = [NSURL URLWithString:nativeURLString];
    UIApplication *application = [UIApplication sharedApplication];

    if ([application canOpenURL:nativeURL]) {
        [application openURL:nativeURL options:@{} completionHandler:nil];
        return;
    }

    NSString *webURLString =
    [NSString stringWithFormat:@"https://www.google.com/maps/dir/?api=1&destination=%f,%f",
     self.companyLocation.latitude,
     self.companyLocation.longitude];
    NSURL *webURL = [NSURL URLWithString:webURLString];
    [application openURL:webURL options:@{} completionHandler:nil];
}

#pragma mark - Route Drawing

- (NSArray<NSValue *> *)decodePolyline:(NSString *)encoded
{
    NSMutableArray<NSValue *> *coordinates = [NSMutableArray array];
    NSInteger index = 0;
    NSInteger latitude = 0;
    NSInteger longitude = 0;
    NSInteger length = encoded.length;

    while (index < length) {
        NSInteger byte = 0;
        NSInteger shift = 0;
        NSInteger result = 0;

        do {
            byte = [encoded characterAtIndex:index++] - 63;
            result |= (byte & 0x1F) << shift;
            shift += 5;
        } while (byte >= 0x20 && index < length);

        NSInteger deltaLatitude = (result & 1) ? ~(result >> 1) : (result >> 1);
        latitude += deltaLatitude;

        shift = 0;
        result = 0;
        do {
            byte = [encoded characterAtIndex:index++] - 63;
            result |= (byte & 0x1F) << shift;
            shift += 5;
        } while (byte >= 0x20 && index < length);

        NSInteger deltaLongitude = (result & 1) ? ~(result >> 1) : (result >> 1);
        longitude += deltaLongitude;

        CLLocationCoordinate2D coordinate = CLLocationCoordinate2DMake(latitude * 1e-5, longitude * 1e-5);
        [coordinates addObject:[NSValue valueWithBytes:&coordinate objCType:@encode(CLLocationCoordinate2D)]];
    }

    return coordinates;
}

- (void)decodeAndDrawPolyline:(NSString *)encoded
{
    NSArray<NSValue *> *points = [self decodePolyline:encoded];
    if (points.count == 0) {
        return;
    }

    GMSMutablePath *path = [GMSMutablePath path];
    for (NSValue *value in points) {
        CLLocationCoordinate2D coordinate;
        [value getValue:&coordinate];
        [path addCoordinate:coordinate];
    }

    if (self.activePolyline) {
        self.activePolyline.map = nil;
    }
    if (self.routeGlowPolyline) {
        self.routeGlowPolyline.map = nil;
    }

    self.routeGlowPolyline = [GMSPolyline polylineWithPath:path];
    self.routeGlowPolyline.strokeColor = [PPLocationAccentColor() colorWithAlphaComponent:0.20];
    self.routeGlowPolyline.strokeWidth = 10.0;
    self.routeGlowPolyline.geodesic = YES;
    self.routeGlowPolyline.map = self.mapView;

    self.activePolyline = [GMSPolyline polylineWithPath:path];
    self.activePolyline.strokeColor = PPLocationAccentColor();
    self.activePolyline.strokeWidth = 4.5;
    self.activePolyline.geodesic = YES;
    self.activePolyline.map = self.mapView;

    GMSCoordinateBounds *bounds = [[GMSCoordinateBounds alloc] initWithPath:path];
    GMSCameraUpdate *cameraUpdate = [GMSCameraUpdate fitBounds:bounds withPadding:76.0];
    [self.mapView animateWithCameraUpdate:cameraUpdate];
}

#pragma mark - Motion

- (BOOL)pp_reduceMotionEnabled
{
    return UIAccessibilityIsReduceMotionEnabled();
}

- (void)pp_prepareEntranceStateIfNeeded
{
    if (self.didPrepareEntrance || self.didRunEntrance) { return; }
    self.didPrepareEntrance = YES;
    // Assistive technology starts from the settled, immediately operable state.
    if ([self pp_reduceMotionEnabled] || UIAccessibilityIsVoiceOverRunning()) { return; }
    for (UIView *view in self.sheetEntranceViews) {
        view.alpha = 0;
        view.transform = CGAffineTransformMakeTranslation(0, PPSpaceMD);
    }
}

- (void)pp_runEntranceIfNeeded
{
    if (self.didRunEntrance) { return; }
    self.didRunEntrance = YES;
    if ([self pp_reduceMotionEnabled] || UIAccessibilityIsVoiceOverRunning()) {
        [self pp_settleEntrance];
        return;
    }
    __weak typeof(self) weakSelf = self;
    self.entranceAnimator = [[UIViewPropertyAnimator alloc] initWithDuration:0.30 dampingRatio:1 animations:^{
        for (UIView *view in weakSelf.sheetEntranceViews) {
            view.alpha = 1;
            view.transform = CGAffineTransformIdentity;
        }
    }];
    [self.entranceAnimator startAnimation];
}

- (void)pp_settleEntrance
{
    [self.entranceAnimator stopAnimation:YES];
    self.entranceAnimator = nil;
    for (UIView *view in self.sheetEntranceViews) {
        view.alpha = 1;
        view.transform = CGAffineTransformIdentity;
    }
}

#pragma mark - UI Builders

- (UIView *)pp_makeStatusCard
{
    UIStackView *status = [[UIStackView alloc] init];
    status.axis = UILayoutConstraintAxisVertical;
    status.spacing = PPSpaceXS;
    status.isAccessibilityElement = YES;
    status.accessibilityIdentifier = @"companyLocation.routeStatus";

    self.routeStatusTitleLabel = [[UILabel alloc] init];
    self.routeStatusTitleLabel.font = PPLocationScaledFont([GM boldFontWithSize:PPFontCallout], UIFontTextStyleCallout);
    self.routeStatusTitleLabel.textColor = PPLocationPrimaryTextColor();
    self.routeStatusTitleLabel.numberOfLines = 0;
    self.routeStatusTitleLabel.adjustsFontForContentSizeCategory = YES;
    self.routeStatusTitleLabel.textAlignment = Language.alignmentForCurrentLanguage;

    self.routeStatusValueLabel = [[UILabel alloc] init];
    self.routeStatusValueLabel.font = PPLocationScaledFont([GM MidFontWithSize:PPFontSubheadline], UIFontTextStyleSubheadline);
    self.routeStatusValueLabel.textColor = PPLocationSecondaryTextColor();
    self.routeStatusValueLabel.numberOfLines = 0;
    self.routeStatusValueLabel.adjustsFontForContentSizeCategory = YES;
    self.routeStatusValueLabel.textAlignment = Language.alignmentForCurrentLanguage;
    [status addArrangedSubview:self.routeStatusTitleLabel];
    [status addArrangedSubview:self.routeStatusValueLabel];
    return status;
}

- (UIButton *)pp_makePrimaryActionButton
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    PPLocationApplyCornerRadius(button, kPPLocationButtonCornerRadius);
    return button;
}

- (UIButton *)pp_makeSecondaryActionButton
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    PPLocationApplyCornerRadius(button, kPPLocationButtonCornerRadius);
    return button;
}

- (NSAttributedString *)pp_attributedButtonTitleWithText:(NSString *)title
                                                primary:(BOOL)primary
                                               vertical:(BOOL)vertical
{
    UIFont *font = PPLocationScaledFont([GM boldFontWithSize:primary ? PPFontHeadline : PPFontCallout],
                                        primary ? UIFontTextStyleHeadline : UIFontTextStyleCallout);
    return [[NSAttributedString alloc] initWithString:title ?: @""
                                          attributes:@{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: primary ? UIColor.whiteColor : PPLocationPrimaryTextColor()
    }];
}

- (void)pp_configureActionButton:(UIButton *)button
                          title:(NSString *)title
                         symbol:(NSString *)symbol
                        primary:(BOOL)primary
                       vertical:(BOOL)vertical
{
    if (!button) { return; }
    BOOL mapControl = button == self.recenterButton;
    BOOL preview = button == self.previewRouteButton;
    UIColor *foreground = primary ? UIColor.whiteColor : PPLocationPrimaryTextColor();
    UIImageSymbolConfiguration *symbols = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold];
    UIImage *image = [[UIImage systemImageNamed:symbol] imageWithConfiguration:symbols];
    button.tintColor = foreground;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.adjustsFontSizeToFitWidth = NO;
    button.titleLabel.lineBreakMode = NSLineBreakByWordWrapping;
    button.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];

    if (@available(iOS 15.0, *)) {
        // An opaque filled configuration gives the same contrast on every OS,
        // including iOS 26, where a clear prominent glass surface hid this title.
        UIButtonConfiguration *configuration = primary
            ? [UIButtonConfiguration filledButtonConfiguration]
            : [UIButtonConfiguration plainButtonConfiguration];
        configuration.attributedTitle = mapControl ? nil : [self pp_attributedButtonTitleWithText:title primary:primary vertical:NO];
        configuration.image = image;
        configuration.imagePlacement = NSDirectionalRectEdgeLeading;
        configuration.imagePadding = PPSpaceSM;
        configuration.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
        configuration.titleLineBreakMode = NSLineBreakByWordWrapping;
        configuration.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceMD, PPSpaceMD, PPSpaceMD);
        configuration.baseForegroundColor = foreground;
        configuration.baseBackgroundColor = primary ? PPLocationAccentColor() : UIColor.clearColor;
        configuration.background.backgroundColor = primary ? PPLocationAccentColor()
            : (preview ? [UIColor ppSecondarySurface] : (mapControl ? PPLocationSurfaceColor() : UIColor.clearColor));
        configuration.background.cornerRadius = kPPLocationButtonCornerRadius;
        configuration.cornerStyle = UIButtonConfigurationCornerStyleFixed;
        configuration.imageColorTransformer = ^UIColor *(UIColor *incoming) {
            return foreground;
        };
        button.configuration = configuration;
        __weak typeof(self) weakSelf = self;
        button.configurationUpdateHandler = ^(UIButton *control) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) { return; }
            UIButtonConfiguration *updated = control.configuration;
            updated.baseForegroundColor = foreground;
            updated.background.backgroundColor = primary
                ? (control.highlighted ? [UIColor ppPressedAction] : PPLocationAccentColor())
                : (control.highlighted ? [UIColor ppSecondarySurface]
                   : (preview ? [UIColor ppSecondarySurface] : (mapControl ? PPLocationSurfaceColor() : UIColor.clearColor)));
            updated.showsActivityIndicator = preview && strongSelf.isLoadingRoute;
            control.configuration = updated;
        };
    } else {
        // Keep the deployment fallback complete without relying on glass APIs.
        [button setAttributedTitle:[self pp_attributedButtonTitleWithText:title primary:primary vertical:NO] forState:UIControlStateNormal];
        [button setImage:image forState:UIControlStateNormal];
        button.backgroundColor = primary ? PPLocationAccentColor() : UIColor.clearColor;
        button.contentEdgeInsets = UIEdgeInsetsMake(PPSpaceMD, PPSpaceMD, PPSpaceMD, PPSpaceMD);
    }
    button.accessibilityLabel = title;
}

- (UIView *)pp_makeMarkerView
{
    UIView *marker = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 132, 74)];
    UIView *callout = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 132, 52)];
    callout.backgroundColor = PPLocationSurfaceColor();
    PPLocationApplyCornerRadius(callout, PPCornerMedium);
    self.markerCalloutView = callout;
    [marker addSubview:callout];
    self.markerEyebrowLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 5, 116, 17)];
    self.markerEyebrowLabel.textAlignment = NSTextAlignmentCenter;
    self.markerEyebrowLabel.font = [GM MidFontWithSize:PPFontCaption1];
    self.markerEyebrowLabel.textColor = PPLocationSecondaryTextColor();
    self.markerTitleLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 23, 116, 24)];
    self.markerTitleLabel.textAlignment = NSTextAlignmentCenter;
    self.markerTitleLabel.font = [GM boldFontWithSize:PPFontCallout];
    self.markerTitleLabel.textColor = PPLocationPrimaryTextColor();
    [callout addSubview:self.markerEyebrowLabel];
    [callout addSubview:self.markerTitleLabel];
    UIImageView *pin = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"mappin.circle.fill"]];
    pin.frame = CGRectMake(55, 52, 22, 22);
    pin.tintColor = PPLocationAccentColor();
    [marker addSubview:pin];
    marker.userInteractionEnabled = NO;
    self.markerView = marker;
    return marker;
}

#pragma mark - Button Feedback

- (void)pp_registerButtonFeedback
{
    NSMutableArray<UIButton *> *buttons = [NSMutableArray arrayWithObjects:
        self.openMapsButton,
        self.previewRouteButton,
        self.recenterButton,
        self.callButton,
        self.supportButton,
        self.shareButton,
        nil];
    if (self.floatingBackButton) {
        [buttons addObject:self.floatingBackButton];
    }
    for (UIButton *button in buttons) {
        [button addTarget:self action:@selector(pp_buttonTouchDown:) forControlEvents:UIControlEventTouchDown];
        [button addTarget:self action:@selector(pp_buttonTouchUp:) forControlEvents:UIControlEventTouchUpInside];
        [button addTarget:self action:@selector(pp_buttonTouchUp:) forControlEvents:UIControlEventTouchUpOutside];
        [button addTarget:self action:@selector(pp_buttonTouchUp:) forControlEvents:UIControlEventTouchCancel];
    }
}

- (void)pp_buttonTouchDown:(UIButton *)button
{
    if ([self pp_reduceMotionEnabled]) {
        return;
    }
    [UIView animateWithDuration:0.10
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        button.transform = CGAffineTransformMakeScale(0.985, 0.985);
        button.alpha = button.enabled ? 0.92 : 0.55;
    } completion:nil];
}

- (void)pp_buttonTouchUp:(UIButton *)button
{
    if ([self pp_reduceMotionEnabled]) {
        button.transform = CGAffineTransformIdentity;
        button.alpha = button.enabled ? 1.0 : 0.55;
        return;
    }
    [UIView animateWithDuration:0.18
                          delay:0.0
         usingSpringWithDamping:0.88
          initialSpringVelocity:0.18
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        button.transform = CGAffineTransformIdentity;
        button.alpha = button.enabled ? 1.0 : 0.55;
    } completion:nil];
}

- (void)pp_applyEnabledState:(BOOL)enabled toButton:(UIButton *)button
{
    button.enabled = enabled;
    button.alpha = enabled ? 1.0 : 0.55;
}

#pragma mark - Status

- (void)pp_setRouteStatusTitleKey:(NSString *)titleKey
                   detailTextKey:(NSString *)detailTextKey
                  detailOverride:(NSString *)detailOverride
                      accentTint:(UIColor *)accentTint
{
    BOOL idle = [titleKey isEqualToString:@"company_location_ready_title"] &&
                [detailTextKey isEqualToString:@"company_location_eta_placeholder"];
    self.routeStatusView.hidden = idle;
    self.routeStatusTitleLabel.text = titleKey.length ? kLang(titleKey) : @"";
    self.routeStatusValueLabel.text = detailOverride.length ? detailOverride : (detailTextKey.length ? kLang(detailTextKey) : @"");
    self.routeStatusView.accessibilityLabel = [self.routeStatusTitleLabel.text isEqualToString:self.routeStatusValueLabel.text]
        ? self.routeStatusTitleLabel.text
        : [NSString stringWithFormat:@"%@. %@", self.routeStatusTitleLabel.text, self.routeStatusValueLabel.text];
    [self.view setNeedsLayout];
    BOOL failure = [titleKey isEqualToString:@"company_location_route_unavailable"];
    // The existing alert owns failure announcements. Loading and ETA announce
    // without moving VoiceOver focus away from the pressed route control.
    if (!idle && !failure && self.view.window && UIAccessibilityIsVoiceOverRunning()) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, self.routeStatusView.accessibilityLabel);
    }
}

#pragma mark - Alerts

- (void)showAlert:(NSString *)message
{
    [PPAlertHelper showInfoIn:self
                        title:kLang(@"company_location_alert_title")
                     subtitle:message
                   completion:nil];
}

#pragma mark - Navigation & Dismiss

- (void)pp_updateNavigationChrome
{
    BOOL isPushed = (self.navigationController.viewControllers.count > 1);
    NSString *symbolName = isPushed ? PPChevronName : @"xmark";
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
    UIImage *image = [[UIImage systemImageNamed:symbolName] imageWithConfiguration:config];
    [self.floatingBackButton setImage:image forState:UIControlStateNormal];
    self.floatingBackButton.accessibilityLabel = isPushed ? kLang(@"Back") : kLang(@"Close");
}

- (void)pp_handleDismissOrBack
{
    UIImpactFeedbackGenerator *feedback = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [feedback impactOccurred];

    if (self.navigationController.viewControllers.count > 1) {
        [self.navigationController popViewControllerAnimated:YES];
    } else if (self.presentingViewController || self.navigationController.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

- (BOOL)accessibilityPerformEscape
{
    [self pp_handleDismissOrBack];
    return YES;
}

- (void)onBack
{
    [self pp_handleDismissOrBack];
}

- (void)pp_setupGestureRecognizers
{
    UISwipeGestureRecognizer *swipeDown = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(pp_handleDismissOrBack)];
    swipeDown.direction = UISwipeGestureRecognizerDirectionDown;
    swipeDown.delegate = self;
    // Restrict dismissal to the title so scrolling details never dismisses.
    self.sheetTitleLabel.userInteractionEnabled = YES;
    [self.sheetTitleLabel addGestureRecognizer:swipeDown];

    if (self.navigationController) {
        self.navigationController.interactivePopGestureRecognizer.enabled = YES;
        self.navigationController.interactivePopGestureRecognizer.delegate = self;
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    if (gestureRecognizer.view == self.sheetTitleLabel) {
        return self.sheetScrollView.contentOffset.y <= 0 &&
            self.sheetScrollView.contentSize.height <= CGRectGetHeight(self.sheetScrollView.bounds) + 1;
    }
    if (gestureRecognizer == self.navigationController.interactivePopGestureRecognizer) {
        return self.navigationController.viewControllers.count > 1;
    }
    return YES;
}

#pragma mark - PPBottomSurface

- (PPBottomSurfaceKind)pp_preferredBottomSurfaceKind
{
    return PPBottomSurfaceKindNone;
}

@end
