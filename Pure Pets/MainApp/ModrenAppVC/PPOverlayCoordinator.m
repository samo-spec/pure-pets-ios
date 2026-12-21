//
//  PPOverlayCoordinator 2.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 24/12/2025.
//


//
//  PPOverlayCoordinator.m
//  PurePets
//

#import "PPOverlayCoordinator.h"
#import <QuartzCore/QuartzCore.h>
#import "AccessViewerVC.h"
#import "PPNavigationController.h"
#import "ChatThreadModel.h"
#import <Pure_Pets-Swift.h>
#import "PetCare/PPPetCareVetViewrVC.h"
#define PPLog(fmt, ...) NSLog((@"[Overlay] " fmt), ##__VA_ARGS__)

@interface PPOverlayCoordinator ()
@property (nonatomic, weak) UIViewController *presenter;
@end

@implementation PPOverlayCoordinator

+ (UIViewController *)pp_resolvedPresenterFrom:(UIViewController *)source
{
    if (!source) {
        return nil;
    }

    UIViewController *presenter = source;

    if ([presenter isKindOfClass:[UITabBarController class]]) {
        UITabBarController *tab = (UITabBarController *)presenter;
        UIViewController *selected = tab.selectedViewController;
        if ([selected isKindOfClass:[UINavigationController class]]) {
            presenter = ((UINavigationController *)selected).topViewController ?: selected;
        } else if (selected) {
            presenter = selected;
        }
    } else if ([presenter isKindOfClass:[UINavigationController class]]) {
        UINavigationController *nav = (UINavigationController *)presenter;
        presenter = nav.topViewController ?: nav;
    }

    while (presenter.presentedViewController && !presenter.presentedViewController.isBeingDismissed) {
        presenter = presenter.presentedViewController;
    }

    if ([presenter isKindOfClass:[UIAlertController class]]) {
        presenter = presenter.presentingViewController ?: presenter;
    }

    return presenter;
}

+ (BOOL)pp_canPresentFrom:(UIViewController *)presenter
{
    if (!presenter) {
        return NO;
    }
    if (presenter.isBeingDismissed) {
        return NO;
    }
    if (presenter.presentedViewController && !presenter.presentedViewController.isBeingDismissed) {
        return NO;
    }
    return YES;
}

- (instancetype)initWithPresenter:(UIViewController *)presenter {
    if (self = [super init]) {
        _presenter = presenter;
    }
    return self;
}

- (UIViewController *)viewControllerForOverlayType:(NSInteger)type {
    UIViewController *vc = nil;

    switch (type) {

        case PPOverlayTypeAddActions:
            //vc = [self buildAddActionsVC];
            PPLog(@"Present Add Actions");
            break;
 
    }
    return vc;
}

- (void)configureSheetIfNeeded:(UIViewController *)vc {
    if (!vc) return;
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    vc.sheetPresentationController.detents = @[
        UISheetPresentationControllerDetent.mediumDetent,
        UISheetPresentationControllerDetent.largeDetent
    ];
    vc.sheetPresentationController.prefersScrollingExpandsWhenScrolledToEdge = NO;
    vc.sheetPresentationController.prefersGrabberVisible = YES;
    vc.sheetPresentationController.preferredCornerRadius = 32;
}

-(void)presentOverlay:(PPOverlayType)type {
    UIViewController *presenter = [PPOverlayCoordinator pp_resolvedPresenterFrom:self.presenter];
    if (![PPOverlayCoordinator pp_canPresentFrom:presenter]) return;
    
    UIViewController *vc = [self viewControllerForOverlayType:type];
    if (!vc) return;

    [self configureSheetIfNeeded:vc];

    UIImpactFeedbackGenerator *gen =
    [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [gen impactOccurred];

    [presenter presentViewController:vc animated:YES completion:nil];
}

- (void)dismissOverlay {
    [self.presenter dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - Builders

- (UIViewController *)baseOverlayVC {
    UIViewController *vc = [UIViewController new];

    vc.view.backgroundColor = [UIColor clearColor];

    UIBlurEffect *blur =
    [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];

    UIVisualEffectView *blurView =
    [[UIVisualEffectView alloc] initWithEffect:blur];
    blurView.translatesAutoresizingMaskIntoConstraints = NO;

    [vc.view addSubview:blurView];

    [NSLayoutConstraint activateConstraints:@[
        [blurView.topAnchor constraintEqualToAnchor:vc.view.topAnchor],
        [blurView.bottomAnchor constraintEqualToAnchor:vc.view.bottomAnchor],
        [blurView.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor],
        [blurView.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor]
    ]];

    return vc;
}

  
 

#pragma mark - Viewer Builders

- (UIViewController *)buildDetailViewerForObject:(id)object fromPresenter:(UIViewController *)presenter {
    UIViewController *detailVC = nil;
    if ([object isKindOfClass:NSClassFromString(@"PetAd")]) {
        // PPPetAdViewerHostingController for PetAd
        Class HostingClass = NSClassFromString(@"PPPetAdViewerHostingController");
        if (HostingClass) {
            UIViewController *vc = [(id)[HostingClass alloc] initWithAd:(PetAd *)object];
            vc.hidesBottomBarWhenPushed = YES;
            detailVC = vc;
            return detailVC;
        }
    } else if ([object isKindOfClass:NSClassFromString(@"PetAccessory")]) {
        // AccessViewerVC for PetAccessory — returned bare for push navigation
        Class AccessViewerVCClass = NSClassFromString(@"AccessViewerVC");
        if (AccessViewerVCClass) {
            AccessViewerVC *vc = [[AccessViewerVCClass alloc] init];
            vc.accessAds = (PetAccessory *)object;
            vc.hidesBottomBarWhenPushed = YES;
            return vc;  // Caller pushes directly onto nav stack
        }
    }
    if (!detailVC) return nil;
    // Wrap in PPNavigationController
    Class NavClass = NSClassFromString(@"PPNavigationController");
    UIViewController *wrapped = detailVC;
    if (NavClass) {
        wrapped = [[NavClass alloc] initWithRootViewController:detailVC];
    }
    wrapped.modalInPresentation = YES;
    if (@available(iOS 16.0, *)) {
        wrapped.modalPresentationStyle = UIModalPresentationPageSheet;
    } else {
        wrapped.modalPresentationStyle = UIModalPresentationFullScreen;
    }
    return wrapped;
}
 
#pragma mark - Static Routing Entry (USED BY HOME)


// MARK: - Chat Routing

- (void)openChatThread:(ChatThreadModel *)thread
{
    [PPOverlayCoordinator pp_openChatThread:thread
                               petAdContext:nil
                                     fromVC:self.presenter
                                   animated:YES];
}


+ (void)pp_openChatThread:(ChatThreadModel *)thread
                   fromVC:(UIViewController *)vc
{
    [self pp_openChatThread:thread petAdContext:nil fromVC:vc];
}

+ (BOOL)pp_openChatThread:(ChatThreadModel *)thread
      supportInquiryDraft:(nullable NSString *)supportInquiryDraft
                   fromVC:(UIViewController *)vc
{
    if (!PPIsUserLoggedIn) {
        [UserManager showPromptOnTopController];
        return NO;
    }
    if (!thread) return NO;

    if (!vc) vc = [AppMgr topViewController];
    if (!vc) return NO;

    UIViewController *presenter = [self pp_resolvedPresenterFrom:vc];
    if (![self pp_canPresentFrom:presenter]) {
        UIViewController *topPresenter =
            [self pp_resolvedPresenterFrom:[AppMgr topViewController]];
        if ([self pp_canPresentFrom:topPresenter]) {
            presenter = topPresenter;
        } else {
            while (presenter.presentedViewController &&
                   !presenter.presentedViewController.isBeingDismissed) {
                presenter = presenter.presentedViewController;
            }
        }
    }
    if (!presenter || presenter.isBeingDismissed) {
        presenter = [AppMgr topViewController];
    }
    if (!presenter || presenter.isBeingDismissed) return NO;

    PPMessagingSwiftUIHostController *chat =
        [[PPMessagingSwiftUIHostController alloc] init];
    NSString *draft = [(supportInquiryDraft ?: @"") stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (draft.length > 0) {
        [chat configureWithChatThread:thread supportInquiryDraft:draft];
    } else {
        [chat configureWithChatThread:thread];
    }

    PPNavigationController *nav =
        [[PPNavigationController alloc] initWithRootViewController:chat];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    nav.modalPresentationCapturesStatusBarAppearance = YES;
    [presenter presentViewController:nav animated:YES completion:nil];
    return YES;
}


+ (BOOL)pp_openChatThread:(ChatThreadModel *)thread
             petAdContext:(nullable PetAd *)petAd
                   fromVC:(UIViewController *)vc
{
    return [self pp_openChatThread:thread
                      petAdContext:petAd
                            fromVC:vc
                          animated:YES];
}


+ (BOOL)pp_openChatThread:(ChatThreadModel *)thread
             petAdContext:(nullable PetAd *)petAd
                   fromVC:(UIViewController *)vc
                 animated:(BOOL)animated
{
    if (!PPIsUserLoggedIn) {
        [UserManager showPromptOnTopController];
        return NO;
    }
    NSLog(@"💬 [Chat] Request to open chat thread");

    if (!thread) {
        NSLog(@"❌ [Chat] Thread is nil, aborting navigation");
        return NO;
    }

    if (!vc) {
        vc = [AppMgr topViewController];
    }
    if (!vc) {
        NSLog(@"❌ [Chat] Source view controller is nil");
        return NO;
    }
    UIViewController *presenter = [self pp_resolvedPresenterFrom:vc];
    if (![self pp_canPresentFrom:presenter]) {
        UIViewController *topPresenter = [self pp_resolvedPresenterFrom:[AppMgr topViewController]];
        if ([self pp_canPresentFrom:topPresenter]) {
            presenter = topPresenter;
        } else {
            NSLog(@"⚠️ [Chat] Presenter is busy, searching top-most presented controller");
            while (presenter.presentedViewController && !presenter.presentedViewController.isBeingDismissed) {
                presenter = presenter.presentedViewController;
            }
        }
    }
    if (!presenter || presenter.isBeingDismissed) {
        presenter = [AppMgr topViewController];
    }

    NSLog(@"📨 [Chat] Thread info | threadID=%@ | messagesCount=%ld",
          thread.ID,
          (long)thread.messagesCount);

    
    NSLog(@"➡️ [Chat] Presenting PPMessagingSwiftUIHostController");

    PPMessagingSwiftUIHostController *chat = [[PPMessagingSwiftUIHostController alloc] init];
    if (petAd) {
        [chat configureWithChatThread:thread petAdContext:petAd];
    } else {
        [chat configureWithChatThread:thread];
    }

    PPNavigationController *nav = [[PPNavigationController alloc] initWithRootViewController:chat];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    nav.modalPresentationCapturesStatusBarAppearance = YES;
    [presenter presentViewController:nav animated:animated completion:nil];

    NSLog(@"✅ [Chat] Chat screen presented successfully");
    return YES;
}

+ (BOOL)pp_openChatThread:(ChatThreadModel *)thread
         accessoryContext:(nullable PetAccessory *)accessory
                   fromVC:(UIViewController *)vc
{
    return [self pp_openChatThread:thread
                  accessoryContext:accessory
                            fromVC:vc
                          animated:YES];
}

+ (BOOL)pp_openChatThread:(ChatThreadModel *)thread
         accessoryContext:(nullable PetAccessory *)accessory
                   fromVC:(UIViewController *)vc
                 animated:(BOOL)animated
{
    return [self pp_openChatThread:thread accessoryContext:accessory
                      inquiryDraft:nil fromVC:vc animated:animated];
}

+ (BOOL)pp_openChatThread:(ChatThreadModel *)thread
         accessoryContext:(nullable PetAccessory *)accessory
             inquiryDraft:(nullable NSString *)draft
                   fromVC:(UIViewController *)vc
                 animated:(BOOL)animated
{
    if (!PPIsUserLoggedIn) {
        [UserManager showPromptOnTopController];
        return NO;
    }
    NSLog(@"💬 [Chat] Request to open chat thread with accessory context");

    if (!thread) {
        NSLog(@"❌ [Chat] Thread is nil, aborting navigation");
        return NO;
    }

    if (!vc) {
        NSLog(@"❌ [Chat] Source view controller is nil");
        return NO;
    }
    UIViewController *presenter = [self pp_resolvedPresenterFrom:vc];
    if (![self pp_canPresentFrom:presenter]) {
        NSLog(@"⚠️ [Chat] Presenter is busy, dropping duplicate open request");
        return NO;
    }

    NSLog(@"📨 [Chat] Thread info | threadID=%@ | accessoryID=%@",
          thread.ID,
          accessory.accessoryID);

    NSLog(@"➡️ [Chat] Presenting PPMessagingSwiftUIHostController with accessory");

    PPMessagingSwiftUIHostController *chat = [[PPMessagingSwiftUIHostController alloc] init];
    if (accessory && draft.length) {
        [chat configureWithChatThread:thread accessoryContext:accessory inquiryDraft:draft];
    } else if (accessory) {
        [chat configureWithChatThread:thread accessoryContext:accessory];
    } else {
        [chat configureWithChatThread:thread];
    }

    PPNavigationController *nav = [[PPNavigationController alloc] initWithRootViewController:chat];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    nav.modalPresentationCapturesStatusBarAppearance = YES;
    [presenter presentViewController:nav animated:animated completion:nil];

    NSLog(@"✅ [Chat] Chat screen with accessory context presented successfully");
    return YES;
}


+ (void)pp_openDetailForObject:(id)object
                        fromVC:(UIViewController *)vc
                    routingNav:(nullable PPNavigationController *)routingNav
{
    if (!object || !vc) return;

    static NSTimeInterval sPPLastDetailOpenTime = 0;
    static NSString *sPPLastDetailObjectId = nil;

    NSTimeInterval now = CACurrentMediaTime();
    NSString *currentObjectId = nil;
    if ([object isKindOfClass:[PetAccessory class]]) {
        currentObjectId = ((PetAccessory *)object).accessoryID;
    } else if ([object isKindOfClass:[PetAd class]]) {
        currentObjectId = ((PetAd *)object).adID;
    } else if ([object isKindOfClass:[ServiceModel class]]) {
        currentObjectId = ((ServiceModel *)object).serviceID;
    }

    if (currentObjectId.length > 0 && [currentObjectId isEqualToString:sPPLastDetailObjectId] && (now - sPPLastDetailOpenTime) < 0.4) {
        return;
    }
    if ((now - sPPLastDetailOpenTime) < 0.25) {
        return;
    }
    sPPLastDetailOpenTime = now;
    sPPLastDetailObjectId = currentObjectId;

    UIViewController *targetVC = nil;
    UIViewController *presentingVC = [self pp_resolvedPresenterFrom:vc];
    if (!presentingVC || presentingVC.isBeingPresented || presentingVC.isBeingDismissed) {
        return;
    }

    // 🐾 PetAd → PPPetAdViewerHostingController
    if ([object isKindOfClass:[PetAd class]]) {
        Class HostingClass = NSClassFromString(@"PPPetAdViewerHostingController");
        UIViewController *viewer = nil;
        if (HostingClass) {
            viewer = [(id)[HostingClass alloc] initWithAd:(PetAd *)object];
        }
        if (!viewer) return;
        viewer.hidesBottomBarWhenPushed = YES;
        targetVC = viewer;

        UINavigationController *nav = routingNav ?: presentingVC.navigationController;
        if (!nav && vc.navigationController) {
            nav = vc.navigationController;
        }

        if (nav) {
            if (nav.transitionCoordinator != nil) {
                return;
            }
            if ([nav.topViewController isMemberOfClass:HostingClass]) {
                return;
            }
            if (nav.topViewController.isBeingPresented || nav.topViewController.isBeingDismissed) {
                return;
            }
            [nav pushViewController:targetVC animated:YES];
        } else {
            PPNavigationController *newNav =
                [[PPNavigationController alloc] initWithRootViewController:targetVC];
            newNav.modalPresentationStyle = UIModalPresentationFullScreen;
            [presentingVC presentViewController:newNav animated:YES completion:nil];
        }
    }

    // 🧩 PetAccessory → AccessViewerVC (push navigation)
    else if ([object isKindOfClass:[PetAccessory class]]) {
        PetAccessory *accessory = (PetAccessory *)object;
        UINavigationController *nav = routingNav ?: presentingVC.navigationController;
        if (!nav && vc.navigationController) {
            nav = vc.navigationController;
        }

        if (nav) {
            if (nav.transitionCoordinator != nil) {
                return;
            }
            if ([nav.topViewController isKindOfClass:[AccessViewerVC class]]) {
                AccessViewerVC *currentViewer = (AccessViewerVC *)nav.topViewController;
                if ([currentViewer.accessAds.accessoryID isEqualToString:accessory.accessoryID]) {
                    return;
                }
            }
            if (nav.topViewController.isBeingPresented || nav.topViewController.isBeingDismissed) {
                return;
            }
        }

        AccessViewerVC *viewer = [AccessViewerVC new];
        viewer.accessAds = accessory;
        viewer.hidesBottomBarWhenPushed = YES;

        if ([vc conformsToProtocol:@protocol(CartQuantityFromViewerDelegate)]) {
            viewer.QtyDelegate = (id<CartQuantityFromViewerDelegate>)vc;
        }
        targetVC = viewer;

        // Push onto existing navigation stack
        if (nav) {
            [nav pushViewController:targetVC animated:YES];
        } else {
            // Fallback: wrap in nav and push
            PPNavigationController *newNav =
                [[PPNavigationController alloc] initWithRootViewController:targetVC];
            newNav.modalPresentationStyle = UIModalPresentationFullScreen;
            [presentingVC presentViewController:newNav animated:YES completion:nil];
        }
    }

    // 🧰 Service
    else if ([object isKindOfClass:[ServiceModel class]]) {
        UINavigationController *nav = routingNav ?: presentingVC.navigationController;
        if (!nav && vc.navigationController) {
            nav = vc.navigationController;
        }

        if (nav) {
            if (nav.transitionCoordinator != nil) {
                return;
            }
            if ([nav.topViewController isKindOfClass:[ServiceViewerViewController class]]) {
                return;
            }
            if (nav.topViewController.isBeingPresented || nav.topViewController.isBeingDismissed) {
                return;
            }
        }

        ServiceViewerViewController *viewer = [ServiceViewerViewController new];
        viewer.service = (ServiceModel *)object;
        viewer.hidesBottomBarWhenPushed = YES;
        targetVC = viewer;

        if (nav) {
            [nav pushViewController:targetVC animated:YES];
        } else {
            PPNavigationController *newNav =
                [[PPNavigationController alloc] initWithRootViewController:targetVC];
            newNav.modalPresentationStyle = UIModalPresentationFullScreen;
            [presentingVC presentViewController:newNav animated:YES completion:nil];
        }
    }

    // 🏥 Vet
    else if ([object isKindOfClass:[VetModel class]]) {
        PPPetCareVetViewrVC *viewer = [[PPPetCareVetViewrVC alloc] initWithVet:(VetModel *)object
                                                                  mainKindName:nil];
        targetVC = viewer;
        [PPFunc presentSheetFrom:presentingVC sheetVC:targetVC detentStyle:PPSheetDetentStyleLargeOnly];
    }

    if (!targetVC) {
        NSLog(@"⚠️ [OverlayCoordinator] Unsupported object: %@", object);
        return;
    }
}


+ (void)setShadowToView:(UIView *)view
{
    if (!view) return;

    // Always allow shadow to render
    view.layer.masksToBounds = NO;

    // Shadow color (dynamic, works in dark/light)
    [view pp_setShadowColor:[UIColor blackColor]];

    // Soft, modern shadow
    view.layer.shadowOpacity = 0.82;
    view.layer.shadowRadius  = 4.0;
    view.layer.shadowOffset  = CGSizeMake(2, 2);

    // 🔑 Performance optimization (VERY IMPORTANT)
    // Match your corner radius if set
    CGFloat radius = view.layer.cornerRadius > 0 ? view.layer.cornerRadius : 16.0;
    view.layer.shadowPath =
        [UIBezierPath bezierPathWithRoundedRect:view.bounds
                                   cornerRadius:radius].CGPath;

    // Improve animation quality
    view.layer.shouldRasterize = YES;
    view.layer.rasterizationScale = UIScreen.mainScreen.scale;
}

@end
 
