//
//  PPUserMenuViewController.m
//  Pure Pets
//
//  Reinvented for PurePets Category-Defining iOS & iPadOS Architecture.
//

#import "PPUserMenuViewController.h"
#import "ProfileVC.h"
#import "PPSelectOptionViewController.h"
#import "CountryCodeModel.h"
#import "PPAlertHelper.h"
#import "PPOfflineBannerView.h"
@import FirebaseAuth;
#import "PPPetProfilesViewController.h"
#import "PPRootTabBarController.h"
#import "SettingVC.h"
#import "CartViewController.h"
#import "OrderHistoryViewController.h"
#import "PPGeneralSupportViewController.h"
#import "LeaveFeedbackViewController.h"
#import "MainController.h"
#import "PPUserSigningManager.h"
#import "Language.h"
#import "PPHUD.h"
#import "Styling.h"
#import "PPDataViewInput.h"
#import "CitiesManager.h"
#import "UserManager.h"
#import <UserNotifications/UserNotifications.h>
#import <Pure_Pets-Swift.h>

@interface PPUserMenuViewController () <PPUserMenuHostingDelegate>
@property (nonatomic, strong) PPUserMenuHostingController *hostingController;
@property (nonatomic, strong) PPPureLensHostPresenter *pureLensPresenter;
@property (nonatomic, assign) BOOL didCaptureNavigationBarHiddenState;
@property (nonatomic, assign) BOOL previousNavigationBarHiddenState;
@property (nonatomic, assign) BOOL countrySaveInProgress;
- (void)pp_applyMarketplaceAccentModeUsesCategoryColors:(BOOL)usesCategoryColors;
@end

@implementation PPUserMenuViewController

#pragma mark - Lifecycle

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.ppSurfaceBase;
    self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    
    self.navigationItem.title = nil;
    [self pp_navBarApplyBase:PPNavBarBaseLayoutAuto button:nil title:nil showBack:NO];
    
    self.pureLensPresenter = [PPPureLensHostPresenter new];

    // Embed Category-Defining SwiftUI Host Controller
    self.hostingController = [PPUserMenuHostingController new];
    self.hostingController.delegate = self;
    
    [self addChildViewController:self.hostingController];
    self.hostingController.view.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.hostingController.view];
    
    [NSLayoutConstraint activateConstraints:@[
        [self.hostingController.view.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.hostingController.view.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.hostingController.view.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.hostingController.view.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
    [self.hostingController didMoveToParentViewController:self];
    [NSNotificationCenter.defaultCenter addObserver:self
                                          selector:@selector(pp_connectivityDidChange:)
                                              name:PPConnectivityDidChangeNotification
                                            object:[PPOfflineBannerView sharedBanner]];
}

- (void)dealloc
{
    [NSNotificationCenter.defaultCenter removeObserver:self name:PPConnectivityDidChangeNotification object:nil];
}

- (void)pp_connectivityDidChange:(NSNotification *)notification
{
    [self.hostingController updateMenuConnectivity:[PPOfflineBannerView sharedBanner].isConnected];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self pp_applyMenuNavigationChromeAnimated:animated];
    self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [self.hostingController updateMenuConnectivity:[PPOfflineBannerView sharedBanner].isConnected];
    [self.hostingController refreshState];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [self pp_restoreMenuNavigationChromeIfNeededAnimated:animated];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    self.view.backgroundColor = UIColor.ppSurfaceBase;
    [self.hostingController refreshState];
}

#pragma mark - Navigation Chrome

- (BOOL)pp_isPresentedAsRootTab
{
    return self.tabBarController != nil &&
           self.navigationController != nil &&
           self.navigationController.viewControllers.firstObject == self;
}

- (void)pp_applyMenuNavigationChromeAnimated:(BOOL)animated
{
    self.navigationItem.title = nil;
    self.navigationItem.leftBarButtonItem = nil;
    self.navigationItem.rightBarButtonItems = nil;
    [self pp_navBarApplyBase:PPNavBarBaseLayoutAuto button:nil title:nil showBack:NO];

    if (![self pp_isPresentedAsRootTab]) {
        return;
    }

    if (!self.didCaptureNavigationBarHiddenState) {
        self.previousNavigationBarHiddenState = self.navigationController.navigationBarHidden;
        self.didCaptureNavigationBarHiddenState = YES;
    }
    [self.navigationController setNavigationBarHidden:YES animated:animated];
}

- (void)pp_restoreMenuNavigationChromeIfNeededAnimated:(BOOL)animated
{
    if (!self.didCaptureNavigationBarHiddenState || !self.navigationController) {
        return;
    }

    [self.navigationController setNavigationBarHidden:self.previousNavigationBarHiddenState animated:animated];
    self.didCaptureNavigationBarHiddenState = NO;
}

#pragma mark - Direct profile country

- (void)pp_presentDirectCountryPicker
{
    if (self.countrySaveInProgress || self.presentedViewController) return;
    NSString *uid = [FIRAuth auth].currentUser.uid;
    if (uid.length == 0) return;
    NSArray<CountryCodeModel *> *countries = [GM getMiddleEastCountriesForLanguage:[Language currentLanguageCode]];
    if (countries.count == 0) {
        [PPAlertHelper showErrorIn:self title:kLang(@"StatusSaveFailed") subtitle:kLang(@"SelectCountry")];
        return;
    }
    __weak typeof(self) weakSelf = self;
    PPSelectOptionViewController *picker = [[PPSelectOptionViewController alloc]
        initWithOptions:countries title:kLang(@"profile_overview_country") row:nil
        presentationStyle:PPSelectOptionPresentationSheet completion:^(id selectedObject) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || self.countrySaveInProgress ||
                ![uid isEqualToString:[FIRAuth auth].currentUser.uid] ||
                ![selectedObject isKindOfClass:CountryCodeModel.class]) return;
            CountryCodeModel *country = selectedObject;
            NSString *dial = [country.phoneCode stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            NSString *iso = [[country.isoCountryCode stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] uppercaseString];
            if (dial.length && ![dial hasPrefix:@"+"]) dial = [@"+" stringByAppendingString:dial];
            if (country.ID <= 0 || dial.length == 0 || iso.length != 2) {
                [PPAlertHelper showErrorIn:self title:kLang(@"StatusSaveFailed") subtitle:kLang(@"SelectCountry")];
                return;
            }
            self.countrySaveInProgress = YES;
            [PPHUD showLoading:kLang(@"Saving")];
            [UsrMgr updateCurrentUserProfileWithValues:@{
                @"CountryID": @(country.ID),
                @"CountryName": country.country ?: @"",
                @"CountryDialCode": dial,
                @"CountryIsoCode": iso
            } completion:^(NSError *error) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) self = weakSelf;
                    [PPHUD dismiss];
                    if (!self) return;
                    self.countrySaveInProgress = NO;
                    if (![uid isEqualToString:[FIRAuth auth].currentUser.uid]) return;
                    if (error) {
                        [PPAlertHelper showErrorIn:self title:kLang(@"StatusSaveFailed") subtitle:error.localizedDescription ?: @""];
                        return;
                    }
                    [self.hostingController refreshState];
                    [PPHUD showSuccess:kLang(@"Saved")];
                });
            }];
        });
    }];
    [self presentViewController:picker animated:YES completion:nil];
}

#pragma mark - PPUserMenuHostingDelegate

- (void)userMenuDidSelectAction:(PPUserMenuActionType)action
{
    switch (action) {
        case PPUserMenuActionTypeProfileCountry:
            if ([PPFunc PPUserCheck]) [self pp_presentDirectCountryPicker];
            break;
        case PPUserMenuActionTypeProfile: {
            if (![PPFunc PPUserCheck]) return;
            ProfileVC *vc = [ProfileVC new];
            vc.view.layer.cornerRadius = 42.0;
            vc.view.backgroundColor = AppBackgroundClr;
            vc.view.clipsToBounds = YES;
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case PPUserMenuActionTypeSavedAddresses: {
            if (![PPFunc PPUserCheck]) return;
            ProfileVC *vc = [ProfileVC new];
            vc.shouldFocusSavedAddressesSection = YES;
            vc.view.layer.cornerRadius = 42.0;
            vc.view.backgroundColor = AppBackgroundClr;
            vc.view.clipsToBounds = YES;
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case PPUserMenuActionTypePets: {
            if (![PPFunc PPUserCheck]) return;
            PPPetProfilesViewController *vc = [PPPetProfilesViewController new];
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case PPUserMenuActionTypeNotificationsInbox: {
            if (![PPFunc PPUserCheck]) return;
            PPRootTabBarController *root = [self.tabBarController isKindOfClass:[PPRootTabBarController class]]
                ? (PPRootTabBarController *)self.tabBarController
                : nil;
            if (root) {
                [root pp_openNotificationsInboxAnimated:YES];
            }
            break;
        }
        case PPUserMenuActionTypeHome: {
            PPRootTabBarController *root = [self.tabBarController isKindOfClass:[PPRootTabBarController class]]
                ? (PPRootTabBarController *)self.tabBarController
                : nil;
            if (root && root.viewControllers.count > 0) {
                root.selectedIndex = 0;
            } else {
                [self.navigationController popToRootViewControllerAnimated:YES];
            }
            break;
        }
        case PPUserMenuActionTypeLogin:
            [self pp_presentLogin];
            break;
        case PPUserMenuActionTypeFavorites: {
            if (![PPFunc PPUserCheck]) return;
            MyItemsViewController *vc = [[MyItemsViewController alloc] initWithMode:MyItemsModeFavorites];
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case PPUserMenuActionTypeMyAds: {
            if (![PPFunc PPUserCheck]) return;
            MyItemsViewController *vc = [[MyItemsViewController alloc] initWithMode:MyItemsModeMyAds];
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case PPUserMenuActionTypeCart: {
            if (![PPFunc PPUserCheck]) return;
            CartViewController *vc = [CartViewController new];
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case PPUserMenuActionTypeAdoptionApplications: {
            [PPAdoptionApplicationsController openFrom:self];
            break;
        }
        case PPUserMenuActionTypePurchased: {
            if (![PPFunc PPUserCheck]) return;
            PurchasedItemsViewController *vc = [PurchasedItemsViewController new];
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case PPUserMenuActionTypeOrders: {
            if (![PPFunc PPUserCheck]) return;
            OrderHistoryViewController *vc = [OrderHistoryViewController new];
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case PPUserMenuActionTypeProduction: {
            if (![PPFunc PPUserCheck]) return;
            MainController *vc = [MainController new];
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case PPUserMenuActionTypeSettings: {
            SettingVC *vc = [SettingVC new];
            vc.hidesBottomBarWhenPushed = YES;
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case PPUserMenuActionTypeSupport: {
            PPGeneralSupportViewController *vc = [PPGeneralSupportViewController new];
            vc.hidesBottomBarWhenPushed = YES;
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case PPUserMenuActionTypeLogout:
            [self pp_presentLogoutFlow];
            break;
        case PPUserMenuActionTypePureLens:
            [self.pureLensPresenter presentFromViewController:self];
            break;
        case PPUserMenuActionTypeAppearanceSystem:
        case PPUserMenuActionTypeAppearanceLight:
        case PPUserMenuActionTypeAppearanceDark:
        case PPUserMenuActionTypeToggleAppearance: {
            UIUserInterfaceStyle currentTheme = [[PPThemeManager sharedManager] loadUserInterfaceStyle];
            UIUserInterfaceStyle visualStyle = self.traitCollection.userInterfaceStyle;
            UIUserInterfaceStyle nextStyle;
            if (action == PPUserMenuActionTypeAppearanceSystem) {
                nextStyle = UIUserInterfaceStyleUnspecified;
            } else if (action == PPUserMenuActionTypeAppearanceLight) {
                nextStyle = UIUserInterfaceStyleLight;
            } else if (action == PPUserMenuActionTypeAppearanceDark) {
                nextStyle = UIUserInterfaceStyleDark;
            } else if (visualStyle == UIUserInterfaceStyleDark) {
                nextStyle = UIUserInterfaceStyleLight;
            } else if (currentTheme == UIUserInterfaceStyleLight) {
                nextStyle = UIUserInterfaceStyleUnspecified;
            } else {
                nextStyle = UIUserInterfaceStyleDark;
            }
            NSString *toastKey = nextStyle == UIUserInterfaceStyleUnspecified ? @"settings_theme_system_active" :
                (nextStyle == UIUserInterfaceStyleDark ? @"quick_access_dark_mode_toast" : @"quick_access_light_mode_toast");
            [[PPThemeManager sharedManager] saveUserInterfaceStyle:nextStyle];
            [[PPThemeManager sharedManager] applyInterfaceStyleGlobally:nextStyle];
            [PPFunc triggerLightHaptic];
            [PPHUD showSuccess:kLang(toastKey)];
            [self.hostingController refreshState];
            break;
        }
        case PPUserMenuActionTypeSwitchLanguage: {
            NSInteger currentLanguage = [Language languageVal];
            NSString *targetLang = (currentLanguage == 1) ? @"en" : @"ar";
            [Language userSelectedLanguage:targetLang];
            [PPFunc triggerLightHaptic];
            [self.hostingController refreshState];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [PPHUD showSuccess:kLang([targetLang isEqualToString:@"en"] ? @"quick_access_lang_en_toast" : @"quick_access_lang_ar_toast")];
            });
            break;
        }
        case PPUserMenuActionTypeRequestNotifications: {
            [PPFunc triggerLightHaptic];
            UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
            [center requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge)
                                  completionHandler:^(BOOL granted, NSError * _Nullable error) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (granted) {
                        [[UIApplication sharedApplication] registerForRemoteNotifications];
                        [PPHUD showSuccess:kLang(@"Allow Alerts")];
                    } else {
                        [PPHUD showInfo:kLang(@"quick_access_notifications_toast")];
                        [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
                    }
                    [self.hostingController refreshState];
                });
            }];
            break;
        }
        case PPUserMenuActionTypeRequestLocation: {
            [PPFunc triggerLightHaptic];
            [PPHUD showInfo:kLang(@"quick_access_location_toast")];
            [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
            break;
        }
        case PPUserMenuActionTypeSetBrandAccentColors:
            [self pp_applyMarketplaceAccentModeUsesCategoryColors:NO];
            break;
        case PPUserMenuActionTypeSetCategoryAccentColors:
            [self pp_applyMarketplaceAccentModeUsesCategoryColors:YES];
            break;
    }
}

- (void)pp_applyMarketplaceAccentModeUsesCategoryColors:(BOOL)usesCategoryColors
{
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    BOOL currentValue = [defaults boolForKey:PPMarketplaceUsesMainKindAccentColorsPreferenceKey];
    if (currentValue == usesCategoryColors) {
        [self.hostingController refreshState];
        return;
    }

    [defaults setBool:usesCategoryColors
                 forKey:PPMarketplaceUsesMainKindAccentColorsPreferenceKey];
    [NSNotificationCenter.defaultCenter
        postNotificationName:PPMarketplaceAccentColorPreferenceDidChangeNotification
                      object:nil];
    [PPFunc triggerLightHaptic];
    [self.hostingController refreshState];

    NSString *modeTitle = kLang(usesCategoryColors
        ? @"settings_marketplace_accent_main_kind"
        : @"settings_marketplace_accent_brand");
    NSString *format = kLang(@"settings_marketplace_accent_updated_format");
    if (format.length > 0 && modeTitle.length > 0) {
        [PPHUD showSuccess:[NSString stringWithFormat:format, modeTitle]];
    }
}

- (void)pp_presentLogin
{
    [PPUserSigningManager presentSignInFrom:self
                            withCountryCode:CitiesManager.shared.CurrentCountry.countryCode
                          presentationStyle:PPSignInPresentationStyleSheet
                       autoDismissOnSuccess:YES
                                     success:^(UserModel *user) {
        [PPFunc reloadAppUI];
        [[AppDataListenerManager shared] stopAllListeners];
        [[AppDataListenerManager shared] startListenersForUser:PPCurrentUser.ID];
        [self.hostingController refreshState];
    } failure:nil cancelled:nil];
}

- (void)pp_presentLogoutFlow
{
    if (!PPIsUserLoggedIn) {
        [self pp_presentLogin];
        return;
    }
    LeaveFeedbackViewController *feedbackVC = [[LeaveFeedbackViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    feedbackVC.onLogout = ^{
        [GM clearUserProfileDefaults];
        [PPFunc reloadAppUI];
        [weakSelf.hostingController refreshState];
    };
    [feedbackVC pp_presentFrom:self];
}

@end
