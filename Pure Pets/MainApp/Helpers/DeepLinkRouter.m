//
//  DeepLinkRouter.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 27/05/2025.
//


#import "DeepLinkRouter.h"
#import <UIKit/UIKit.h>
#import "PetAd.h"
#import "PetAccessoryManager.h"
#import "AccessViewerVC.h"
#import "PPPetProfile.h"
#import "PPPetProfileManager.h"
#import "PPPetProfileEditorViewController.h"

@protocol PPPetAdViewerHostingControllerRouting <NSObject>
- (UIViewController *)initWithAd:(PetAd *)ad;
@end

@protocol PPPetPassportFolioHostingControllerRouting <NSObject>
- (UIViewController *)initWithPet:(PPPetProfile *)pet
                            image:(UIImage * _Nullable)image
                         ownerUID:(NSString *)ownerUID
                           onBack:(dispatch_block_t)onBack
                           onEdit:(dispatch_block_t)onEdit;
@end

@interface DeepLinkRouter ()
- (void)popTopViewController;
@end

@implementation DeepLinkRouter

+ (instancetype)shared {
    static DeepLinkRouter *sharedInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sharedInstance = [[DeepLinkRouter alloc] init];
    });
    return sharedInstance;
}

- (BOOL)handleURL:(NSURL *)url {
    if (!url) {
        NSLog(@"❌ DeepLinkRouter: nil URL passed to handleURL");
        return NO;
    }
    if (![[url scheme] isEqualToString:@"purepets"]) return NO;

    NSString *host = url.host;
    NSArray *pathComponents = url.pathComponents;
    if (!pathComponents) {
        NSLog(@"❌ DeepLinkRouter: nil pathComponents for URL: %@", url);
        return NO;
    }

    if ([host isEqualToString:@"petad"] && pathComponents.count > 1) {
        NSString *adID = pathComponents[1];
        [self navigateToPetAdWithID:adID];
        return YES;
    }

    if ([host isEqualToString:@"accessory"] && pathComponents.count > 1) {
        NSString *accessoryID = pathComponents[1];
        [self navigateToAccessoryWithID:accessoryID];
        return YES;
    }

    if ([host isEqualToString:@"passport"] && pathComponents.count > 1) {
        NSString *petID = pathComponents[1];
        [self navigateToPetPassportWithID:petID];
        return YES;
    }

    return NO;
}

#pragma mark - Navigation Handlers

/// QR passport links resolve only inside the currently authenticated owner's
/// pet collection. A copied pet ID alone never grants access to private fields.
- (void)navigateToPetPassportWithID:(NSString *)petID {
    NSString *cleanPetID = [petID stringByTrimmingCharactersInSet:
                            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *ownerUID = [PPPetProfileManager sharedManager].resolvedUID;
    if (cleanPetID.length == 0 || ownerUID.length == 0 ||
        [cleanPetID containsString:@"/"]) {
        return;
    }

    __weak typeof(self) weakSelf = self;
    [[PPPetProfileManager sharedManager]
        fetchPetProfilesForCurrentUserWithCompletion:^(NSArray<PPPetProfile *> * _Nullable pets,
                                                        NSError * _Nullable error) {
        DeepLinkRouter *strongSelf = weakSelf;
        if (!strongSelf || error ||
            ![ownerUID isEqualToString:[PPPetProfileManager sharedManager].resolvedUID]) {
            return;
        }

        PPPetProfile *matchedPet = nil;
        for (PPPetProfile *candidate in pets) {
            if ([candidate.petID isEqualToString:cleanPetID]) {
                matchedPet = candidate;
                break;
            }
        }
        if (!matchedPet) {
            NSLog(@"DeepLinkRouter: passport %@ is not owned by the active account", cleanPetID);
            return;
        }

        Class hostingClass = NSClassFromString(@"PPPetPassportFolioHostingController");
        if (!hostingClass) {
            NSLog(@"DeepLinkRouter: PPPetPassportFolioHostingController unavailable");
            return;
        }

        id<PPPetPassportFolioHostingControllerRouting> allocatedHost =
            (id<PPPetPassportFolioHostingControllerRouting>)[hostingClass alloc];
        __weak typeof(strongSelf) weakRouter = strongSelf;

        dispatch_block_t onBack = ^{
            [weakRouter popTopViewController];
        };
        dispatch_block_t onEdit = ^{
            DeepLinkRouter *router = weakRouter;
            if (!router ||
                ![ownerUID isEqualToString:[PPPetProfileManager sharedManager].resolvedUID]) {
                return;
            }
            PPPetProfileEditorViewController *editor =
                [[PPPetProfileEditorViewController alloc] initWithPet:matchedPet];
            editor.hidesBottomBarWhenPushed = YES;
            [router pushToRootViewController:editor];
        };

        UIViewController *folio = [allocatedHost initWithPet:matchedPet
                                                       image:nil
                                                    ownerUID:ownerUID
                                                      onBack:onBack
                                                      onEdit:onEdit];
        folio.hidesBottomBarWhenPushed = YES;
        [strongSelf pushToRootViewController:folio];
    }];
}

- (void)popTopViewController {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = nil;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            UIWindowScene *windowScene = (UIWindowScene *)scene;
            for (UIWindow *candidate in windowScene.windows) {
                if (candidate.isKeyWindow || candidate.rootViewController) {
                    window = candidate;
                    break;
                }
            }
            if (window) break;
        }
        if (!window) {
            window = UIApplication.sharedApplication.delegate.window ?:
                     UIApplication.sharedApplication.keyWindow;
        }
        UIViewController *root = window.rootViewController;
        if (!root) return;

        UIViewController *presenter = root;
        if ([presenter isKindOfClass:UITabBarController.class]) {
            UIViewController *selected = ((UITabBarController *)presenter).selectedViewController;
            if (selected) presenter = selected;
        }
        while (presenter.presentedViewController &&
               !presenter.presentedViewController.isBeingDismissed) {
            presenter = presenter.presentedViewController;
        }

        if ([presenter isKindOfClass:UINavigationController.class]) {
            UINavigationController *navigation = (UINavigationController *)presenter;
            if (navigation.viewControllers.count > 1) {
                [navigation popViewControllerAnimated:YES];
            } else {
                [navigation dismissViewControllerAnimated:YES completion:nil];
            }
        } else if (presenter.navigationController) {
            [presenter.navigationController popViewControllerAnimated:YES];
        } else {
            [presenter dismissViewControllerAnimated:YES completion:nil];
        }
    });
}

- (void)navigateToPetAdWithID:(NSString *)adID {
    if (adID.length == 0) return;

    __weak typeof(self) weakSelf = self;
    [PetAdManager fetchAdsWithIDs:@[adID] completion:^(NSArray<PetAd *> *ads) {
        PetAd *ad = ads.firstObject;
        if (!ad) {
            NSLog(@"❌ DeepLinkRouter: pet ad not found for id %@", adID);
            return;
        }

        Class HostingClass = NSClassFromString(@"PPPetAdViewerHostingController");
        if (!HostingClass) {
            NSLog(@"❌ DeepLinkRouter: PPPetAdViewerHostingController unavailable");
            return;
        }

        id<PPPetAdViewerHostingControllerRouting> allocatedViewer =
            (id<PPPetAdViewerHostingControllerRouting>)[HostingClass alloc];
        UIViewController *vc = [allocatedViewer initWithAd:ad];
        vc.hidesBottomBarWhenPushed = YES;
        [(weakSelf ?: DeepLinkRouter.shared) pushToRootViewController:vc];
    }];
}

- (void)navigateToAccessoryWithID:(NSString *)accessoryID {
    if (accessoryID.length == 0) return;

    PetAccessory *cachedAccessory =
        [[PetAccessoryManager sharedManager] getAccessoryID:accessoryID];
    if (cachedAccessory) {
        AccessViewerVC *viewer = [AccessViewerVC new];
        viewer.accessAds = cachedAccessory;
        viewer.hidesBottomBarWhenPushed = YES;
        [self pushToRootViewController:viewer];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [PetAccessoryManager fetchAccessoriesWithIDs:@[accessoryID]
                                      completion:^(NSArray<PetAccessory *> *accessories) {
        PetAccessory *accessory = accessories.firstObject;
        if (!accessory) {
            NSLog(@"❌ DeepLinkRouter: accessory not found for id %@", accessoryID);
            return;
        }

        AccessViewerVC *viewer = [AccessViewerVC new];
        viewer.accessAds = accessory;
        viewer.hidesBottomBarWhenPushed = YES;
        [(weakSelf ?: DeepLinkRouter.shared) pushToRootViewController:viewer];
    }];
}

- (void)pushToRootViewController:(UIViewController *)vc {
    if (!vc) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = nil;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if ([scene isKindOfClass:UIWindowScene.class]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                for (UIWindow *w in ws.windows) {
                    if (w.isKeyWindow || w.rootViewController) {
                        window = w;
                        break;
                    }
                }
                if (window) break;
            }
        }
        if (!window) {
            window = UIApplication.sharedApplication.delegate.window ?: UIApplication.sharedApplication.keyWindow;
        }
        if (!window) {
            NSLog(@"❌ DeepLinkRouter: nil window, aborting push");
            return;
        }
        UIViewController *root = window.rootViewController;
        if (!root) {
            NSLog(@"❌ DeepLinkRouter: nil rootViewController, aborting push");
            return;
        }

        UIViewController *presenter = root;
        if ([presenter isKindOfClass:UITabBarController.class]) {
            UITabBarController *tab = (UITabBarController *)presenter;
            UIViewController *selected = tab.selectedViewController;
            if ([selected isKindOfClass:UINavigationController.class]) {
                presenter = selected;
            }
        }

        while (presenter.presentedViewController && !presenter.presentedViewController.isBeingDismissed) {
            presenter = presenter.presentedViewController;
        }

        if ([presenter isKindOfClass:UINavigationController.class]) {
            [(UINavigationController *)presenter pushViewController:vc animated:YES];
        } else if (presenter.navigationController) {
            [presenter.navigationController pushViewController:vc animated:YES];
        } else {
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
            nav.modalPresentationStyle = UIModalPresentationFullScreen;
            [presenter presentViewController:nav animated:YES completion:nil];
        }
    });
}

@end
