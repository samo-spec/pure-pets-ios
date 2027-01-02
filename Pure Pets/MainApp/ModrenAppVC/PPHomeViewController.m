#import "PPHomeViewController.h"

#import "AddNewAccessory.h"
#import "AddNewAd.h"
#import "AppClasses.h"
#import "CartManager.h"
#import "CartViewController.h"
#import "LocationPickerViewController.h"
#import "MainKindsArrayManager.h"
#import "MainKindsModel.h"
#import "PPOrderDetailsRouter.h"
#import "OrderHistoryViewController.h"
#import "PPAdSharingHelper.h"
#import "PPBannersManager.h"
#import "PPBrowseHistoryManager.h"
#import "PPChatsFunc.h"
#import "PPDataViewInput.h"
#import "PPMarketplaceDataViewBridge.h"
#import "PPFirebaseSessionBridge.h"
#import "PPFunc.h"
#import "PPHomeHelper.h"
#import "PPHomeLocationSheetViewController.h"
#import "PPHUD.h"
#import "PPNavigationController.h"
#import "PPNovaChatViewController.h"
#import "PPOverlayCoordinator.h"
#import "PPPetCareViewController.h"
#import "PPPetProfile.h"
#import "PPPetProfileEditorViewController.h"
#import "PPPetProfilesViewController.h"
#import "UserManager.h"
#import "PPRootTabBarController.h"
#import "PPSaveForLaterManager.h"
#import "PPSearchViewController.h"
#import "PPUniversalCell.h"
#import "PPUniversalCellHelper.h"
#import "PPUniversalCellViewModel.h"
#import "PetAccessory.h"
#import "PetAccessoryManager.h"
#import "PetAd.h"
#import "PetAdManager.h"
#import "ServiceModel.h"
@import FirebaseFirestore;
#import <Pure_Pets-Swift.h>
#import <SafariServices/SafariServices.h>
#import <float.h>
#import <math.h>
#import <os/signpost.h>

static os_log_t PPHomeShellPerformanceLog(void)
{
    static os_log_t log;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        log = os_log_create("com.purepets", "HomeSwiftUI");
    });
    return log;
}

static NSString *PPHomeShellString(id value)
{
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }
    return [(NSString *)value
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSArray<MainKindsModel *> *PPHomeShellMainKinds(void)
{
    NSArray<MainKindsModel *> *kinds = PPMainKindsArray;
    if (kinds.count == 0) {
        kinds = MainKindsArrayManager.shared.MainKindsArray;
    }
    return [kinds isKindOfClass:NSArray.class] ? kinds : @[];
}

// A resolved card can outlive its target. Recheck the server document before
// constructing viewer models, some of which accept old permissive defaults.
static NSDictionary *PPHomeCampaignPublicRecord(NSDictionary *raw, NSString *type)
{
    if (!raw.count) return nil;
    NSMutableDictionary *data = raw.mutableCopy;
    [data removeObjectsForKeys:[data allKeysForObject:NSNull.null]];
    for (NSString *key in @[@"isBlocked", @"blocked", @"isDeleted", @"deleted", @"isDisabled", @"disabled",
                            @"isArchived", @"archived", @"isSold", @"sold"]) {
        if ([data[key] respondsToSelector:@selector(boolValue)] && [data[key] boolValue]) return nil;
    }
    NSArray *inactive = @[@"blocked", @"deleted", @"disabled", @"inactive", @"archived", @"sold", @"hidden", @"restricted"];
    for (NSString *key in @[@"status", @"accountStatus", @"publicationStatus", @"visibilityStatus"]) {
        if ([inactive containsObject:PPHomeShellString(data[key]).lowercaseString]) return nil;
    }
    id expiry = data[@"expiresAt"] ?: data[@"expiryDate"] ?: data[@"expirationDate"];
    if (expiry) {
        NSDate *end = nil;
        if ([expiry isKindOfClass:NSDate.class]) end = expiry;
        else if ([expiry respondsToSelector:@selector(dateValue)]) end = [expiry dateValue];
        else if ([expiry isKindOfClass:NSNumber.class]) end = [NSDate dateWithTimeIntervalSince1970:[expiry doubleValue] / 1000.0];
        else if ([expiry isKindOfClass:NSString.class]) {
            NSISO8601DateFormatter *parser = [NSISO8601DateFormatter new];
            end = [parser dateFromString:expiry];
            if (!end) {
                parser.formatOptions |= NSISO8601DateFormatWithFractionalSeconds;
                end = [parser dateFromString:expiry];
            }
        }
        if (!end || end.timeIntervalSinceNow <= 0) return nil;
    }
    NSString *status = PPHomeShellString(data[@"status"]).lowercaseString;
    if ([type isEqualToString:@"ad"]) {
        BOOL approved = [data[@"isApproved"] isEqual:@YES] ||
            [PPHomeShellString(data[@"approvalStatus"]).lowercaseString isEqual:@"approved"];
        BOOL active = [data[@"status"] isEqual:@1] || [@[@"active", @"published"] containsObject:status];
        BOOL visible = !raw[@"visibility"] || [data[@"visibility"] isEqual:@0] ||
            [PPHomeShellString(data[@"visibility"]).lowercaseString isEqual:@"public"];
        if (!approved || !active || !visible) return nil;
        data[@"status"] = @(PetAdStatusActive);
        data[@"visibility"] = @(PetAdVisibilityPublic);
        data[@"isApproved"] = @YES;
    } else if ([type isEqualToString:@"service"]) {
        NSString *verification = PPHomeShellString(data[@"verificationStatus"]).lowercaseString;
        if (verification.length && ![@[@"verified", @"approved", @"active"] containsObject:verification]) return nil;
        if ([@[@"pending", @"rejected", @"draft", @"unavailable"] containsObject:status]) return nil;
    } else if ([type isEqualToString:@"category"]) {
        BOOL visible = raw[@"is_visible_in_user_app"] ? [raw[@"is_visible_in_user_app"] isEqual:@YES] :
            ([data[@"isVisibleInUserApp"] isEqual:@YES] || [data[@"visible"] isEqual:@YES] || [data[@"isVisible"] isEqual:@YES]);
        if (!visible) return nil;
    } else if (![data[@"showInAppMarket"] isEqual:@YES] || [data[@"noStock"] isEqual:@YES]) {
        return nil;
    }
    return data;
}

@interface PPHomeViewController ()
@property (nonatomic, strong) PPHomeHostingController *homeHostingController;
@property (nonatomic, strong) UIActivityIndicatorView *campaignSpinner;
@property (nonatomic, assign) NSUInteger campaignGeneration;
@end

@implementation PPHomeViewController

#pragma mark - Lifecycle and compatibility host

- (instancetype)init
{
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _mainKindsLayoutMode = PPMainKindsLayoutModeCollapsed;
    }
    return self;
}

- (instancetype)initWithNibName:(NSString *)nibNameOrNil
                         bundle:(NSBundle *)nibBundleOrNil
{
    self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil];
    if (self) {
        _mainKindsLayoutMode = PPMainKindsLayoutModeCollapsed;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self) {
        _mainKindsLayoutMode = PPMainKindsLayoutModeCollapsed;
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];

    self.view.backgroundColor = UIColor.ppBackground;
    self.navigationItem.largeTitleDisplayMode =
        UINavigationItemLargeTitleDisplayModeNever;

    PPHomeHostingController *host =
        [[PPHomeHostingController alloc] initWithOwner:self];
    self.homeHostingController = host;
    [self addChildViewController:host];
    host.view.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:host.view];
    [NSLayoutConstraint activateConstraints:@[
        [host.view.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [host.view.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [host.view.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [host.view.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];
    [host didMoveToParentViewController:self];

    if (self.initialSelectedMainKindID > 0) {
        [host setInitialMainKindID:self.initialSelectedMainKindID];
    }
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];

    if ([self.tabBarController
            isKindOfClass:PPRootTabBarController.class]) {
        PPRootTabBarController *root =
            (PPRootTabBarController *)self.tabBarController;
        [root setPremiumTabDockViewHidden:NO animation:NO];
        [root pp_setBottomNavigationHidden:NO animated:animated];
    }
    [self.homeHostingController homeWillAppear];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [self pp_cancelCampaignLookup];
    [self.homeHostingController homeWillDisappear];
    [self.navigationController setNavigationBarHidden:NO animated:animated];
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    [self.homeHostingController homeDidDisappear];
}

- (void)setInitialSelectedMainKindID:(NSInteger)initialSelectedMainKindID
{
    _initialSelectedMainKindID = initialSelectedMainKindID;
    if (self.isViewLoaded && initialSelectedMainKindID > 0) {
        [self.homeHostingController
            setInitialMainKindID:initialSelectedMainKindID];
    }
}

- (void)pp_homeRefresh
{
    [self.homeHostingController refresh];
}

- (CGFloat)pp_homeBottomContentClearance
{
    if ([self.tabBarController
            isKindOfClass:PPRootTabBarController.class]) {
        return [(PPRootTabBarController *)self.tabBarController
            pp_currentBottomNavigationContentClearance];
    }
    return 8.0;
}

- (void)pp_homeHandleReselection
{
    [self.homeHostingController handleReselection];
}

#pragma mark - Command routes

- (void)pp_homeOpenSearch
{
    // Search is owned by the root tab controller. Present it there rather
    // than from the embedded Home child, avoiding competing UIKit presenters
    // while SwiftUI is still handling the Home command tap.
    PPRootTabBarController *root =
        [self.tabBarController isKindOfClass:PPRootTabBarController.class]
            ? (PPRootTabBarController *)self.tabBarController
            : nil;
    if (root) {
        [root activateSearchIfNeeded];
        return;
    }

    // Defensive fallback for Home instances hosted outside the root tabs.
    UIViewController *presenter = self;
    while (presenter.presentedViewController && !presenter.presentedViewController.isBeingDismissed) {
        presenter = presenter.presentedViewController;
    }
    if (!presenter.viewIfLoaded.window || presenter.isBeingDismissed) {
        return;
    }
    PPSearchViewController *search = [PPSearchViewController new];
    PPNavigationController *navigation =
        [[PPNavigationController alloc] initWithRootViewController:search];
    navigation.modalPresentationStyle = UIModalPresentationFullScreen;
    [presenter presentViewController:navigation animated:YES completion:nil];
}

- (void)pp_homeOpenCart
{
    if (![PPAuthGateCoordinator.shared requireAuthForRoute:PPAuthPendingRouteCart petProfile:nil from:self]) {
        return;
    }
    CartViewController *cart = [CartViewController new];
    [PPHomeHelper pushViewControllerSafely:cart from:self animated:YES];
}

- (void)pp_homeOpenNotifications
{
    if (![PPAuthGateCoordinator.shared requireAuthForRoute:PPAuthPendingRouteNotificationsInbox petProfile:nil from:self]) {
        return;
    }
    PPRootTabBarController *root = [self.tabBarController isKindOfClass:PPRootTabBarController.class]
        ? (PPRootTabBarController *)self.tabBarController : nil;
    [root pp_openNotificationsInboxAnimated:YES];
}

- (void)pp_homeOpenObject:(id)object
{
    [self pp_homeOpenObject:object from:self];
}

- (void)pp_homeOpenObject:(id)object from:(UIViewController *)source
{
    if (!object) {
        return;
    }
    if ([object isKindOfClass:PetAd.class]) {
        PetAd *advertisement = object;
        [PPBrowseHistoryManager.shared
            trackItemWithType:PPBrowseItemTypeAd
                   mainKindID:advertisement.category];
    } else if ([object isKindOfClass:PetAccessory.class]) {
        PetAccessory *accessory = object;
        [PPBrowseHistoryManager.shared
            trackItemWithType:PPBrowseItemTypeAccessory
                   mainKindID:accessory.petMainCategoryID];
    }

    [PPOverlayCoordinator pp_openDetailForObject:object
                                         fromVC:source
                                     routingNav:nil];
}

- (void)pp_homeOpenMainKind:(NSObject *)object
{
    if (![object isKindOfClass:MainKindsModel.class]) {
        return;
    }
    MainKindsModel *mainKind = (MainKindsModel *)object;

    os_log_t log = PPHomeShellPerformanceLog();
    os_signpost_id_t signpostID = os_signpost_id_generate(log);
    os_signpost_interval_begin(
        log,
        signpostID,
        "home.category.route",
        "kind=%{public}@",
        mainKind.KindName ?: @""
    );

    PPDataViewInput *input =
        [PPDataViewInput inputWithMainKind:mainKind
                              sourceTarget:PPDeepLinkTargetAds
                                    source:PPInputSourceHomeMainKindsSection];
    input.mainKindsArr = PPHomeShellMainKinds();
    input.initialSectionOverride = @(PPDataSectionAds);

    PPMarketplaceDataViewController *destination =
        [[PPMarketplaceDataViewController alloc] initWithInput:input];
    destination.pp_transitionStyle = PPTransitionStyleNone;
    BOOL didPush =
        [PPHomeHelper pushViewControllerSafely:destination
                                          from:self
                                      animated:YES];
    os_signpost_interval_end(
        log,
        signpostID,
        "home.category.route",
        "status=%{public}@",
        didPush ? @"success" : @"failed"
    );
}

- (UIViewController *)buildDataViewVCForTarget:(PPDeepLinkTarget)target
                                  mainKind:(MainKindsModel *)mainKind
                                    source:(PPInputSource)source
{
    PPDataViewInput *input =
        [PPDataViewInput inputWithMainKind:mainKind
                              sourceTarget:target
                                    source:source];
    if (!input) {
        return nil;
    }
    input.mainKindsArr = PPHomeShellMainKinds();
    input.initialSectionOverride =
        @([PPHomeHelper sectionFromSourceTarget:target]);

    PPMarketplaceDataViewController *destination =
        [[PPMarketplaceDataViewController alloc] initWithInput:input];
    destination.pp_transitionStyle = PPTransitionStyleNone;
    return destination;
}

- (void)pp_homeOpenDeepLinkTarget:(PPDeepLinkTarget)target
                         mainKind:(NSObject *)object
                           source:(PPInputSource)source
{
    MainKindsModel *mainKind =
        [object isKindOfClass:MainKindsModel.class]
            ? (MainKindsModel *)object
            : nil;
    UIViewController *destination = nil;
    if (target == PPDeepLinkTargetAllCategories) {
        PPDataViewInput *input =
            [PPDataViewInput inputWithMainKindsArr:PPHomeShellMainKinds()
                                      sourceTarget:target
                                            source:source];
        destination = [[PPMarketplaceDataViewController alloc] initWithInput:input];
        destination.pp_transitionStyle = PPTransitionStyleNone;
    } else {
        destination =
            [self buildDataViewVCForTarget:target
                                  mainKind:mainKind
                                    source:source];
    }
    if (destination) {
        [PPHomeHelper pushViewControllerSafely:destination
                                          from:self
                                      animated:YES];
    }
}

- (void)pp_homeOpenPetProfiles
{
    if (![PPAuthGateCoordinator.shared requireAuthForRoute:PPAuthPendingRoutePetProfiles petProfile:nil from:self]) {
        return;
    }
    UIViewController *destination = [PPPetProfilesViewController new];
    [PPHomeHelper pushViewControllerSafely:destination
                                      from:self
                                  animated:YES];
}

- (void)pp_homeOpenPureLens
{
    [self.homeHostingController openPureLens];
}

- (void)pp_homeOpenPetEditor:(NSObject *)object
{
    PPPetProfile *pet =
        [object isKindOfClass:PPPetProfile.class]
            ? (PPPetProfile *)object
            : nil;
    if (![PPAuthGateCoordinator.shared requireAuthForRoute:PPAuthPendingRoutePetEditor petProfile:pet from:self]) {
        return;
    }
    UIViewController *destination =
        [[PPPetProfileEditorViewController alloc] initWithPet:pet];
    [PPHomeHelper pushViewControllerSafely:destination
                                      from:self
                                  animated:YES];
}

- (void)pp_homeOpenOrder:(NSObject *)object
{
    if (![object isKindOfClass:PPOrder.class]) {
        return;
    }
    PPOrder *order = (PPOrder *)object;
    UIViewController *destination =
        [PPOrderDetailsRouter controllerWithOrder:order];
    [PPHomeHelper pushViewControllerSafely:destination
                                      from:self
                                  animated:YES];
}

- (void)pp_homeOpenOrderHistory
{
    if (![PPAuthGateCoordinator.shared requireAuthForRoute:PPAuthPendingRouteOrderHistory petProfile:nil from:self]) {
        return;
    }
    [PPHomeHelper pushViewControllerSafely:[OrderHistoryViewController new]
                                      from:self
                                  animated:YES];
}

- (void)pp_homeOpenCareSection:(NSInteger)section
                      mainKind:(NSObject *)object
{
    MainKindsModel *mainKind =
        [object isKindOfClass:MainKindsModel.class]
            ? (MainKindsModel *)object
            : nil;
    PPPetCareInitialSection initialSection =
        (section == PPPetCareInitialSectionVeterinarians || section == PPPetCareInitialSectionClinics)
            ? (PPPetCareInitialSection)section
            : PPPetCareInitialSectionMedicines;
    PPPetCareViewController *destination =
        [[PPPetCareViewController alloc]
            initWithInitialSection:initialSection
                         mainKind:mainKind];
    destination.hidesBottomBarWhenPushed = YES;
    [PPHomeHelper pushViewControllerSafely:destination
                                      from:self
                                  animated:YES];
}

- (void)pp_homeOpenCommunity
{
    PPCommunityViewController *destination = [PPCommunityViewController new];
    destination.hidesBottomBarWhenPushed = YES;
    [PPHomeHelper pushViewControllerSafely:destination
                                      from:self
                                  animated:YES];
}

- (void)pp_homeOpenAdoption
{
    AdoptPetsViewController *destination =
        [AdoptPetsViewController new];
    destination.pp_transitionStyle = PPTransitionStyleNone;
    [PPHomeHelper pushViewControllerSafely:destination
                                      from:self
                                  animated:YES];
}

- (void)pp_homeOpenProviderCategoryIdentifier:(NSString *)identifier
                                     titleKey:(NSString *)titleKey
                                  subtitleKey:(NSString *)subtitleKey
{
    ProviderCompaniesListVC *destination =
        [ProviderCompaniesListVC new];
    destination.selectedProviderCategoryIdentifier =
        PPHomeShellString(identifier);
    destination.selectedProviderCategoryTitleKey =
        PPHomeShellString(titleKey);
    destination.selectedProviderCategorySubtitleKey =
        PPHomeShellString(subtitleKey);
    [PPHomeHelper pushViewControllerSafely:destination
                                      from:self
                                  animated:YES];
}

- (void)pp_homeOpenNova
{
    [PPNovaChatViewController presentNovaFromViewController:self];
}

#pragma mark - Promotion routes

- (BOOL)pp_campaignSourceVisible:(UIViewController *)source
{
    return source.viewIfLoaded.window && !source.presentedViewController &&
        (!source.navigationController || source.navigationController.topViewController == source) &&
        !source.isBeingDismissed && !source.isMovingFromParentViewController;
}

- (void)pp_campaignUnavailable:(PPHomePromoCarouselCard *)card
{
    [PPHomePromoCarouselManager.sharedManager recordActionEvent:@"actionFailed" card:card];
    [PPHUD showInfo:kLang(@"home_campaign_unavailable")];
}

- (void)pp_cancelCampaignRevalidation:(NSNotification *)notification
{
    [self pp_cancelCampaignLookup];
}

- (void)pp_cancelCampaignLookup
{
    [NSNotificationCenter.defaultCenter removeObserver:self name:PPHomeCampaignRevalidationCancelled object:nil];
    self.campaignGeneration++;
    if (!self.campaignSpinner) return;
    [self.campaignSpinner removeFromSuperview];
    self.campaignSpinner = nil;
    [NSNotificationCenter.defaultCenter postNotificationName:@"PPHomeCampaignLookupActive" object:@NO];
}

// Loading belongs to the presenting screen, so a pop or tab change never
// leaves a global HUD over another experience. Late callbacks are ignored.
- (NSUInteger)pp_beginCampaignLookup:(PPHomePromoCarouselCard *)card from:(UIViewController *)source
{
    [self pp_cancelCampaignLookup];
    NSUInteger generation = self.campaignGeneration;
    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    spinner.bounds = CGRectMake(0, 0, 72, 72);
    spinner.center = CGPointMake(CGRectGetMidX(source.view.bounds), CGRectGetMidY(source.view.bounds));
    spinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
                               UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    spinner.backgroundColor = UIColor.secondarySystemBackgroundColor;
    spinner.layer.cornerRadius = 16;
    spinner.accessibilityLabel = kLang(@"home_campaign_loading");
    spinner.isAccessibilityElement = YES;
    [source.view addSubview:spinner];
    [spinner startAnimating];
    self.campaignSpinner = spinner;
    [NSNotificationCenter.defaultCenter postNotificationName:@"PPHomeCampaignLookupActive" object:@YES];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, spinner.accessibilityLabel);
    __weak typeof(self) weakSelf = self;
    __weak UIViewController *weakSource = source;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 12 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || generation != self.campaignGeneration) return;
        [self pp_cancelCampaignLookup];
        if ([self pp_campaignSourceVisible:weakSource]) [self pp_campaignUnavailable:card];
    });
    return generation;
}

- (void)pp_openCampaignTarget:(NSDictionary *)action card:(PPHomePromoCarouselCard *)card from:(UIViewController *)source
{
    NSString *type = action[@"type"];
    NSString *documentID = action[@"targetId"];
    NSString *collection = @{@"ad":@"pet_ads", @"product":@"petAccessories", @"accessory":@"petAccessories",
                             @"service":@"serviceOffers", @"category":@"MainKindsCollection"}[type];
    if (!collection || !documentID.length) {
        [self pp_campaignUnavailable:card];
        return;
    }
    NSUInteger generation = [self pp_beginCampaignLookup:card from:source];
    __weak typeof(self) weakSelf = self;
    __weak UIViewController *weakSource = source;
    FIRDocumentReference *ref = [[[FIRFirestore firestore] collectionWithPath:collection] documentWithPath:documentID];
    [ref getDocumentWithSource:FIRFirestoreSourceServer completion:^(FIRDocumentSnapshot *snapshot, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            UIViewController *presenter = weakSource;
            if (!self || generation != self.campaignGeneration) return;
            [self pp_cancelCampaignLookup];
            if (![self pp_campaignSourceVisible:presenter]) return;
            if (error || !snapshot.exists || ![PPHomePromoCarouselManager.sharedManager isCurrentCard:card]) {
                [self pp_campaignUnavailable:card];
                return;
            }
            NSDictionary *data = PPHomeCampaignPublicRecord(snapshot.data, type);
            if (!data) {
                [self pp_campaignUnavailable:card];
                return;
            }
            id target = nil;
            if ([type isEqualToString:@"category"]) {
                MainKindsModel *kind = [[MainKindsModel alloc] initWithDict:data];
                kind.documentID = snapshot.documentID;
                if (!data[@"ID"] && [snapshot.documentID rangeOfString:@"^[0-9]+$" options:NSRegularExpressionSearch].location == 0) {
                    kind.ID = snapshot.documentID.integerValue;
                }
                if (kind.isVisibleInUserApp && kind.ID > 0) {
                    UIViewController *destination = [self buildDataViewVCForTarget:PPDeepLinkTargetAccessories
                                                                         mainKind:kind
                                                                           source:PPInputSourceHomeAccessoriesSection];
                    if (destination) {
                        [PPHomeHelper pushViewControllerSafely:destination from:presenter animated:YES];
                        return;
                    }
                }
            } else if ([type isEqualToString:@"ad"]) {
                PetAd *ad = [[PetAd alloc] initWithDictionary:data documentID:snapshot.documentID];
                if (ad.isApproved && !ad.isDeleted && !ad.isBlocked && !ad.isSold &&
                    ad.status == PetAdStatusActive && ad.visibility == PetAdVisibilityPublic &&
                    (!ad.expiresAt || ad.expiresAt.timeIntervalSinceNow > 0)) target = ad;
            } else if ([type isEqualToString:@"service"]) {
                ServiceModel *service = [[ServiceModel alloc] initWithDictionary:data documentID:snapshot.documentID];
                if (service.isLive) target = service;
            } else {
                PetAccessory *item = [[PetAccessory alloc] initWithDictionary:data documentID:snapshot.documentID];
                if (item.showInAppMarket && item.isPurchasable) target = item;
            }
            if (target) [self pp_homeOpenObject:target from:presenter];
            else [self pp_campaignUnavailable:card];
        });
    }];
}

- (void)pp_showCampaignList:(PPHomePromoCarouselCard *)card from:(UIViewController *)source
{
    NSArray *items = card.resolvedAction[@"items"];
    BOOL offers = [card.resolvedAction[@"screenKey"] isEqual:@"offers"];
    if (offers) {
        items = [PPHomePromoCarouselManager.sharedManager.cards filteredArrayUsingPredicate:
            [NSPredicate predicateWithBlock:^BOOL(PPHomePromoCarouselCard *item, NSDictionary *bindings) {
                return item.resolvedAction.count && [PPHomePromoCarouselManager.sharedManager isCurrentCard:item] &&
                    ![item.resolvedAction[@"screenKey"] isEqual:@"offers"];
            }]];
    }
    if (!items.count) {
        [self pp_campaignUnavailable:card];
        return;
    }
    __weak typeof(self) weakSelf = self;
    __block __weak UIViewController *weakList = nil;
    PPHomeCampaignListController *list = [[PPHomeCampaignListController alloc]
        initWithTitle:offers ? kLang(@"home_campaign_offers") : card.localizedTitleText
                items:items
            selection:^(NSObject *object) {
        __strong typeof(weakSelf) self = weakSelf;
        UIViewController *presenter = weakList;
        if (![self pp_campaignSourceVisible:presenter] || self.campaignSpinner.window) return;
        if (![PPHomePromoCarouselManager.sharedManager isCurrentCard:card]) {
            [self pp_campaignUnavailable:card];
        } else if ([object isKindOfClass:PPHomePromoCarouselCard.class]) {
            [self pp_routeCampaign:(PPHomePromoCarouselCard *)object from:presenter];
        } else if ([object isKindOfClass:NSDictionary.class] && [card.resolvedAction[@"items"] containsObject:object]) {
            [self pp_openCampaignTarget:(NSDictionary *)object card:card from:presenter];
        }
    }];
    weakList = list;
    list.onDisappear = ^{ [weakSelf pp_cancelCampaignLookup]; };
    [PPHomeHelper pushViewControllerSafely:list from:source animated:YES];
}

- (void)pp_presentCampaignURL:(NSString *)value card:(PPHomePromoCarouselCard *)card from:(UIViewController *)source
{
    if (![self pp_campaignSourceVisible:source]) return;
    NSURL *url = [NSURL URLWithString:value];
    if (![PPHomePromoCarouselManager.sharedManager isCurrentCard:card] ||
        ![url.scheme.lowercaseString isEqualToString:@"https"] || !url.host.length || url.user || url.password) {
        [self pp_campaignUnavailable:card];
        return;
    }
    SFSafariViewController *browser = [[SFSafariViewController alloc] initWithURL:url];
    [PPFunc presentSheetFrom:source sheetVC:browser detentStyle:PPSheetDetentStyle80];
}

- (void)pp_openVerifiedExternalCampaign:(PPHomePromoCarouselCard *)card from:(UIViewController *)source
{
    NSDictionary *action = card.resolvedAction;
    NSString *type = action[@"type"];
    if ([type isEqualToString:@"web"]) {
        [self pp_presentCampaignURL:action[@"url"] card:card from:source];
    } else if ([type isEqualToString:@"appLink"] || [type isEqualToString:@"whatsapp"]) {
        BOOL universal = [type isEqualToString:@"appLink"];
        NSURL *url = nil;
        if (universal) {
            if ([action[@"universalLink"] length]) url = [NSURL URLWithString:action[@"universalLink"]];
        } else {
            // Use the approved text verbatim, including Arabic, emoji and literal '+'.
            NSURLComponents *components = [NSURLComponents componentsWithString:@"https://wa.me"];
            components.path = [@"/" stringByAppendingString:[action[@"phoneNumber"] substringFromIndex:1]];
            components.queryItems = @[[NSURLQueryItem queryItemWithName:@"text" value:action[@"message"]]];
            components.percentEncodedQuery = [components.percentEncodedQuery stringByReplacingOccurrencesOfString:@"+" withString:@"%2B"];
            url = components.URL;
        }
        __weak typeof(self) weakSelf = self;
        __weak UIViewController *weakSource = source;
        void (^opened)(BOOL) = ^(BOOL success) {
            if (success || ![weakSelf pp_campaignSourceVisible:weakSource] ||
                ![PPHomePromoCarouselManager.sharedManager isCurrentCard:card]) return;
            if (universal) [weakSelf pp_presentCampaignURL:action[@"fallbackUrl"] card:card from:weakSource];
            else [weakSelf pp_campaignUnavailable:card];
        };
        if (!url) { opened(NO); return; }
        NSDictionary *options = universal ? @{UIApplicationOpenURLOptionUniversalLinksOnly:@YES} : @{};
        [UIApplication.sharedApplication openURL:url options:options completionHandler:opened];
    }
}

- (void)pp_routeCampaign:(PPHomePromoCarouselCard *)card from:(UIViewController *)source
{
    if (![self pp_campaignSourceVisible:source] || self.campaignSpinner.window) return;
    PPHomePromoCarouselManager *manager = PPHomePromoCarouselManager.sharedManager;
    NSDictionary *action = card.resolvedAction;
    NSString *type = action[@"type"];
    if (!type.length || ![manager isCurrentCard:card]) {
        [self pp_campaignUnavailable:card];
        return;
    }
    [manager recordActionEvent:@"cardTapped" card:card];
    [manager recordActionEvent:@"actionInitiated" card:card];
    if ([type isEqualToString:@"web"] || [type isEqualToString:@"appLink"] || [type isEqualToString:@"whatsapp"]) {
        NSUInteger generation = [self pp_beginCampaignLookup:card from:source];
        __weak typeof(self) weakSelf = self;
        __weak UIViewController *weakSource = source;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(pp_cancelCampaignRevalidation:)
                                                   name:PPHomeCampaignRevalidationCancelled object:manager];
        [manager revalidateCard:card completion:^(BOOL current) {
            __strong typeof(weakSelf) self = weakSelf;
            UIViewController *presenter = weakSource;
            if (!self || generation != self.campaignGeneration) return;
            [self pp_cancelCampaignLookup];
            if (![self pp_campaignSourceVisible:presenter]) return;
            if (!current) { [self pp_campaignUnavailable:card]; return; }
            [self pp_openVerifiedExternalCampaign:card from:presenter];
        }];
    } else if ([type isEqualToString:@"collection"] || [action[@"screenKey"] isEqual:@"offers"]) {
        [self pp_showCampaignList:card from:source];
    } else if ([type isEqualToString:@"screen"]) {
        NSString *key = action[@"screenKey"];
        UIViewController *destination = nil;
        if ([key isEqualToString:@"pureLens"]) {
            if (source != self) {
                [source.navigationController popToViewController:self animated:NO];
            }
            [self pp_homeOpenPureLens];
            return;
        } else if ([key isEqualToString:@"marketplace"] || [key isEqualToString:@"services"]) {
            BOOL services = [key isEqualToString:@"services"];
            destination = [self buildDataViewVCForTarget:services ? PPDeepLinkTargetServices : PPDeepLinkTargetAccessories
                                                mainKind:nil
                                                  source:services ? PPInputSourceHomeServicesSection : PPInputSourceHomeAccessoriesSection];
        } else if ([key isEqualToString:@"petProfiles"] || [key isEqualToString:@"savedItems"]) {
            if (!UserManager.sharedManager.isUserLoggedIn) {
                [UserManager showPromptOnTopController];
                return;
            }
            if ([key isEqualToString:@"savedItems"]) destination = [[MyItemsViewController alloc] initWithMode:MyItemsModeFavorites];
            else destination = [PPPetProfilesViewController new];
        }
        if (destination) [PPHomeHelper pushViewControllerSafely:destination from:source animated:YES];
        else [self pp_campaignUnavailable:card];
    } else {
        [self pp_openCampaignTarget:action card:card from:source];
    }
}

- (void)pp_homeOpenPromoCard:(NSObject *)object interaction:(NSString *)interaction
{
    if ([object isKindOfClass:PPHomePromoCarouselCard.class] && ![interaction isEqualToString:@"secondary"]) {
        [self pp_routeCampaign:(PPHomePromoCarouselCard *)object from:self];
    }
}

#pragma mark - Location routes

- (void)pp_homeOpenLocationPicker
{
    LocationPickerViewController *picker =
        [LocationPickerViewController new];
    picker.nearbyDiscoveryPresentation = YES;
    if (self.homeHostingController) {
        CLLocationCoordinate2D coordinate = self.homeHostingController.homeLocationCoordinate;
        if (CLLocationCoordinate2DIsValid(coordinate) &&
            (fabs(coordinate.latitude) >= DBL_EPSILON || fabs(coordinate.longitude) >= DBL_EPSILON)) {
            picker.initialCoordinate = coordinate;
        }
    }
    picker.hidesBottomBarWhenPushed = YES;

    __weak typeof(self) weakSelf = self;
    void (^applyCoordinate)(CLLocationCoordinate2D, NSString *) =
        ^(CLLocationCoordinate2D coordinate, NSString *title) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self ||
            !CLLocationCoordinate2DIsValid(coordinate) ||
            (fabs(coordinate.latitude) < DBL_EPSILON &&
             fabs(coordinate.longitude) < DBL_EPSILON)) {
            return;
        }
        NSString *resolvedTitle = PPHomeShellString(title);
        if (resolvedTitle.length == 0) {
            resolvedTitle =
                kLang(@"Select your location") ?: @"Select your location";
        }
        [self.homeHostingController
            applyManualLocationWithLatitude:coordinate.latitude
                                  longitude:coordinate.longitude
                                      title:resolvedTitle];
    };

    picker.onLocationConfirmed = ^(GMSAddress *address) {
        if (!address) {
            return;
        }
        NSString *title =
            [LocationPickerViewController titleFromAddress:address];
        if (title.length == 0 && address.lines.count > 0) {
            title = [address.lines componentsJoinedByString:@", "];
        }
        if (title.length == 0) {
            title = address.country;
        }
        applyCoordinate(address.coordinate, title);
    };
    picker.onCoordinateConfirmed =
        ^(CLLocationCoordinate2D coordinate, NSString *title) {
        applyCoordinate(coordinate, title);
    };

    if (self.navigationController) {
        [self.navigationController pushViewController:picker animated:YES];
    } else {
        [PPFunc presentFloatingSheetFrom:self
                                 sheetVC:picker
                             detentStyle:PPSheetDetentStyle80];
    }
}

- (void)pp_homePresentLocationOptions
{
    if (self.presentedViewController ||
        self.isBeingPresented ||
        self.isBeingDismissed) {
        return;
    }

    PPHomeLocationSheetViewController *sheet =
        [[PPHomeLocationSheetViewController alloc] init];
    sheet.sheetTitleText =
        kLang(@"home_location_sheet_title") ?: @"Choose your smart location";
    sheet.sheetSubtitleText =
        kLang(@"home_location_sheet_subtitle") ?:
            @"Use your current position or choose an area manually.";

    NSString *areaName =
        PPHomeShellString(self.homeHostingController.homeLocationAreaName);
    sheet.currentLocationTitle =
        areaName.length > 0
            ? areaName
            : (kLang(@"Select your location") ?: @"Select your location");

    NSInteger presentation =
        self.homeHostingController.homeLocationPresentationRawValue;
    BOOL needsSettings = presentation == 3 || presentation == 4;
    NSString *subtitleKey = @"home_location_sheet_current_subtitle_unset";
    if (needsSettings) {
        subtitleKey = @"home_location_sheet_current_subtitle_denied";
    } else if (self.homeHostingController.homeLocationUsesManualSelection) {
        subtitleKey = @"home_location_sheet_current_subtitle_manual";
    } else if (presentation == 2) {
        subtitleKey = @"home_location_sheet_current_subtitle_auto";
    }
    sheet.currentLocationSubtitle = kLang(subtitleKey) ?: @"";
    sheet.showsUseCurrentLocationAction = !needsSettings;
    sheet.showsOpenSettingsAction = needsSettings;
    sheet.recentLocations = @[];

    __weak typeof(self) weakSelf = self;
    sheet.onUseCurrentLocation = ^{
        [weakSelf.homeHostingController useAutomaticLocation];
    };
    sheet.onChangeArea = ^{
        [weakSelf pp_homeOpenLocationPicker];
    };
    sheet.onOpenSettings = ^{
        [weakSelf pp_homeOpenLocationSettings];
    };

    [sheet pp_presentFrom:self completion:nil];
}

- (void)pp_homeOpenLocationSettings
{
    NSURL *url =
        [NSURL URLWithString:UIApplicationOpenSettingsURLString];
    if ([UIApplication.sharedApplication canOpenURL:url]) {
        [UIApplication.sharedApplication
            openURL:url
            options:@{}
            completionHandler:nil];
    }
}

#pragma mark - Universal card delegate

- (void)PPUniversalCell_tapCard:
    (PPUniversalCellViewModel *)universalModel
{
    [self pp_homeOpenObject:universalModel.ModelObject];
}

- (void)PPUniversalCell_commitQuantity:(PPUniversalCellViewModel *)model
                              quantity:(NSInteger)quantity
                            completion:(PPUniversalCartCompletion)completion
{
    [self pp_homeApplyQuantity:quantity toModel:model completion:completion];
}

- (void)PPUniversalCell_changeQuantity:(PPUniversalCellViewModel *)model
                              quantity:(NSInteger)quantity
{
    [self pp_homeApplyQuantity:quantity toModel:model completion:nil];
}

- (void)pp_homeApplyQuantity:(NSInteger)quantity
                    toModel:(PPUniversalCellViewModel *)model
                 completion:(PPUniversalCartCompletion _Nullable)completion
{
    if (![PPUniversalCellSwiftUIBridge usesQuantityControlForViewModel:model] ||
        model.requiresVariantSelection || quantity < 0) {
        if (completion) completion(NO, NO);
        return;
    }

    PetAccessory *accessory = model.ModelObject;
    if (!accessory.accessoryID.length || (completion && !UserManager.sharedManager.isUserLoggedIn)) {
        if (completion) completion(NO, NO);
        return;
    }

    NSInteger stockLimit = MAX(accessory.quantity, 0);
    if (quantity > 0 && (!accessory.isPurchasable || stockLimit <= 0 || stockLimit == NSNotFound)) {
        if (completion) {
            completion(NO, NO);
        } else {
            [PPHUD showError:kLang(@"Out of stock")];
            [self pp_homePublishCartMutation];
        }
        return;
    }
    // Only legacy callers can accept a clamped count with an explanatory HUD.
    if (quantity > stockLimit) {
        if (completion) {
            completion(NO, NO);
            return;
        }
        [PPHUD showInfo:
            [NSString stringWithFormat:@"%@ %ld %@",
                kLang(@"Only") ?: @"Only",
                (long)stockLimit,
                kLang(@"left in stock") ?: @"left in stock"]];
    }

    CartManager *cart = CartManager.sharedManager;
    CartItem *existing = [cart getCartItemForItemID:accessory.accessoryID];
    if (quantity == 0 && !existing) {
        if (completion) completion(NO, NO);
        else [self pp_homePublishCartMutation];
        return;
    }

    NSInteger safeQuantity = MIN(quantity, stockLimit);
    BOOL adding = !existing;
    __weak typeof(self) weakSelf = self;
    PPUniversalCartCompletion finish = ^(BOOL accepted, BOOL cancelled) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self && accepted) {
            if (safeQuantity == 0) [PPFunc triggerWarningHaptic];
            else if (safeQuantity == 1) [PPFunc triggerLightHaptic];
            else [PPFunc triggerMediumHaptic];
        }
        if (self && !completion && adding && !cancelled) {
            if (!accepted) {
                [PPHUD showError:kLang(@"Out of stock")];
            } else if (safeQuantity == 1) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    [PPAddToCartSuccessToast showWithTitle:(kLang(@"ItemAddedToCart") ?: @"Item added to cart")];
                });
            }
        }
        [self pp_homePublishCartMutation];
        if (completion) completion(accepted, cancelled);
    };

    void (^finishEdit)(BOOL) = ^(BOOL success) { finish(success, NO); };
    if (quantity == 0) {
        [cart removeItem:existing completion:finishEdit];
        return;
    }

    CartItem *item =
        [[CartItem alloc] initWithAccessory:accessory
                                  quantity:safeQuantity];
    if (existing) {
        [cart updateQuantity:safeQuantity forItem:item completion:finishEdit];
    } else {
        [cart addItem:item presentingViewController:self completion:finish];
    }
}

- (void)pp_homePublishCartMutation
{
    [NSNotificationCenter.defaultCenter
        postNotificationName:kCartUpdatedNotification
                      object:nil];
}

- (void)PPUniversalCell_tapShare:
    (PPUniversalCellViewModel *)universalModel
{
    if (!PPIsUserLoggedIn) {
        [UserManager showPromptOnTopController];
        return;
    }
    if ([universalModel.ModelObject isKindOfClass:PetAd.class]) {
        [PPAdSharingHelper
            sharePetAd:(PetAd *)universalModel.ModelObject
            fromViewController:self];
    }
}

- (void)PPUniversalCell_tapEdit:
    (PPUniversalCellViewModel *)universalModel
{
    id model = universalModel.ModelObject;
    if ([model isKindOfClass:PetAd.class]) {
        AddNewAd *editor = [AddNewAd new];
        editor.mode = AdEditorModeEdit;
        editor.editingAd = model;
        UINavigationController *navigation =
            [[UINavigationController alloc]
                initWithRootViewController:editor];
        navigation.modalPresentationStyle =
            UIModalPresentationFullScreen;
        [self presentViewController:navigation
                           animated:YES
                         completion:nil];
    } else if ([model isKindOfClass:PetAccessory.class]) {
        AddNewAccessory *editor = [AddNewAccessory new];
        editor.editingAccessory = model;
        __weak typeof(self) weakSelf = self;
        editor.onFinish = ^(__unused PetAccessory *result,
                            __unused BOOL isEdit) {
            [weakSelf pp_homeRefresh];
        };
        UINavigationController *navigation =
            [[UINavigationController alloc]
                initWithRootViewController:editor];
        navigation.modalPresentationStyle =
            UIModalPresentationFullScreen;
        [self presentViewController:navigation
                           animated:YES
                         completion:nil];
    }
}

- (void)PPUniversalCell_tapDelete:
    (PPUniversalCellViewModel *)universalModel
{
    if (!PPIsUserLoggedIn ||
        ![universalModel.ModelObject isKindOfClass:PetAd.class]) {
        if (!PPIsUserLoggedIn) {
            [UserManager showPromptOnTopController];
        }
        return;
    }
    __weak typeof(self) weakSelf = self;
    [GM showDeleteConfirmationFrom:self
                             title:kLang(@"Confirm Deletion")
                           message:kLang(
                               @"Are you sure you want to delete this item?"
                           )
                        completion:^(BOOL confirmed) {
        if (!confirmed) {
            return;
        }
        [PetAdManager.sharedManager
            deletePetAd:(PetAd *)universalModel.ModelObject
             completion:^(__unused NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf pp_homeRefresh];
            });
        }];
    }];
}

- (void)PPUniversalCell_tapVisibilityToggle:
    (PPUniversalCellViewModel *)universalModel
{
    if (!PPIsUserLoggedIn) {
        [UserManager showPromptOnTopController];
        return;
    }
    BOOL visible = !universalModel.isPubliclyVisible;
    __weak typeof(self) weakSelf = self;
    void (^completion)(NSError *) = ^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) {
                return;
            }
            if (error) {
                [PPHUD showError:kLang(@"Error")
                        subtitle:error.localizedDescription];
                return;
            }
            [self pp_homeRefresh];
        });
    };

    if ([universalModel.ModelObject isKindOfClass:PetAd.class]) {
        PetAd *advertisement = universalModel.ModelObject;
        [PetAdManager.sharedManager
            updatePetAdID:advertisement.adID
               visibility:visible
                    ? PetAdVisibilityPublic
                    : PetAdVisibilityHidden
               completion:completion];
    } else if ([universalModel.ModelObject
                   isKindOfClass:PetAccessory.class]) {
        PetAccessory *accessory = universalModel.ModelObject;
        [PetAccessoryManager.sharedManager
            updateAccessoryID:accessory.accessoryID
              showInAppMarket:visible
                   completion:completion];
    }
}

- (NSString *)pp_homeOwnerIDForViewModel:
    (PPUniversalCellViewModel *)viewModel
{
    id model = viewModel.ModelObject;
    for (NSString *key in @[
             @"ownerID",
             @"serviceOwnerID",
             @"userID",
             @"providerId",
         ]) {
        SEL selector = NSSelectorFromString(key);
        if ([model respondsToSelector:selector]) {
            id value = [model valueForKey:key];
            NSString *identifier = PPHomeShellString(value);
            if (identifier.length > 0) {
                return identifier;
            }
        }
    }
    return @"";
}

- (void)PPUniversalCell_tapChat:
    (PPUniversalCellViewModel *)universalModel
{
    if (!PPIsUserLoggedIn) {
        [UserManager showPromptOnTopController];
        return;
    }
    NSString *ownerID =
        [self pp_homeOwnerIDForViewModel:universalModel];
    if (ownerID.length == 0) {
        [PPHUD showInfo:
            kLang(@"bb_dataview_full_details_contact_unavailable")];
        return;
    }
    NSString *currentUserID =
        UserManager.sharedManager.currentUser.ID ?: @"";
    if ([ownerID isEqualToString:currentUserID]) {
        [PPHUD showInfo:
            kLang(@"bb_dataview_full_details_chat_self_unavailable")];
        return;
    }

    PetAd *petAd = [universalModel.ModelObject isKindOfClass:PetAd.class]
        ? (PetAd *)universalModel.ModelObject : nil;
    NSString *adID = [petAd.adID copy];
    __weak typeof(self) weakSelf = self;
    [ChManager.sharedManager openChatFromController:self
        user:nil peerUID:ownerID contextType:adID.length ? @"pet_ad" : nil
        contextID:adID.length ? adID : nil petAd:petAd accessory:nil inquiryDraft:nil
        canPresent:^BOOL{
            return [ownerID isEqualToString:[weakSelf pp_homeOwnerIDForViewModel:universalModel]] &&
                (!petAd || (universalModel.ModelObject == petAd && (!adID.length || [adID isEqualToString:petAd.adID])));
        } completion:nil];
}

- (void)PPUniversalCell_tapReport:
    (PPUniversalCellViewModel *)universalModel
{
    [PPMarketplaceDataViewBridge presentReportForItem:universalModel from:self];
}

- (void)PPUniversalCell_tapSaveForLater:
    (PPUniversalCellViewModel *)universalModel
{
    NSString *itemID = PPHomeShellString(universalModel.ModelID);
    if (itemID.length == 0) {
        [PPHUD showError:kLang(@"SomethingWentWrong")];
        return;
    }
    PPSaveForLaterManager *manager =
        PPSaveForLaterManager.sharedManager;
    if ([manager isItemSaved:itemID]) {
        CartItem *item = [CartItem new];
        item.itemID = itemID;
        item.name = universalModel.title ?: @"";
        [manager removeItem:item];
        [PPHUD showInfo:kLang(@"saved_for_later_removed_toast")
               subtitle:nil
                  delay:2.5];
    } else {
        [manager saveViewModelForLater:universalModel];
        [PPHUD showSuccess:kLang(@"saved_for_later_added_toast")
                  subtitle:nil
                     delay:2.5];
    }
}

@end
