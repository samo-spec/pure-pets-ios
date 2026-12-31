// Tab-bar route adapter for the SwiftUI adoption editor.
// The hosting controller owns presentation and the editor owns all draft,
// media and submission state. This adapter owns the app's custom tab dock.
#import "AddAdoptPetViewController.h"
#import "Pure_Pets-Swift.h"

static inline UISemanticContentAttribute PPAdoptCurrentSemanticAttribute(void) {
    return Language.isRTL
        ? UISemanticContentAttributeForceRightToLeft
        : UISemanticContentAttributeForceLeftToRight;
}

@interface AddAdoptPetViewController ()
- (void)pp_dismissForm;
- (void)pp_setPremiumTabDockHidden:(BOOL)hidden animated:(BOOL)animated;
@end

@implementation AddAdoptPetViewController

- (instancetype)init {
    self = [super init];
    if (self) {
        self.modalPresentationStyle = UIModalPresentationFullScreen;
        self.hidesBottomBarWhenPushed = YES;
    }
    return self;
}

- (instancetype)initWithPet:(AdoptPetModel *)pet {
    self = [super init];
    if (self) {
        _editingPet = pet;
        self.modalPresentationStyle = UIModalPresentationFullScreen;
        self.hidesBottomBarWhenPushed = YES;
    }
    return self;
}

- (UIModalPresentationStyle)modalPresentationStyle {
    return UIModalPresentationFullScreen;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.modalPresentationStyle = UIModalPresentationFullScreen;
    UISemanticContentAttribute attr = PPAdoptCurrentSemanticAttribute();
    self.view.semanticContentAttribute = attr;
    if (self.navigationController) {
        self.navigationController.modalPresentationStyle = UIModalPresentationFullScreen;
        self.navigationController.view.semanticContentAttribute = attr;
        self.navigationController.navigationBar.semanticContentAttribute = attr;
    }

    __weak typeof(self) weakSelf = self;
    AddAdoptPetHostingController *host = [[AddAdoptPetHostingController alloc] initWithPet:self.editingPet
                                                                                 onDismiss:^{
        [weakSelf pp_dismissForm];
    } onSuccess:^{
        [weakSelf pp_dismissForm];
    }];
    [self addChildViewController:host];
    host.view.translatesAutoresizingMaskIntoConstraints = NO;
    host.view.semanticContentAttribute = attr;
    [self.view addSubview:host.view];
    [NSLayoutConstraint activateConstraints:@[
        [host.view.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [host.view.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [host.view.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [host.view.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
    [host didMoveToParentViewController:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    UISemanticContentAttribute attr = PPAdoptCurrentSemanticAttribute();
    self.view.semanticContentAttribute = attr;
    if (self.navigationController) {
        self.navigationController.view.semanticContentAttribute = attr;
        self.navigationController.navigationBar.semanticContentAttribute = attr;
    }
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    [self pp_setPremiumTabDockHidden:YES animated:animated];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    BOOL exiting = self.isMovingFromParentViewController || self.isBeingDismissed || self.navigationController.isBeingDismissed;
    if (exiting) {
        [self pp_setPremiumTabDockHidden:NO animated:animated];
    }
}

- (void)pp_setPremiumTabDockHidden:(BOOL)hidden animated:(BOOL)animated
{
    if ([self.tabBarController respondsToSelector:@selector(setPremiumTabDockViewHidden:animation:)]) {
        [(id)self.tabBarController setPremiumTabDockViewHidden:hidden animation:animated];
    }
}

- (void)pp_dismissForm {
    BOOL isRootOfPresentedNav = (self.navigationController.presentingViewController != nil &&
                                 self.navigationController.viewControllers.firstObject == self);
    if (isRootOfPresentedNav) {
        [self.navigationController dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    if (self.navigationController) {
        [self.navigationController popViewControllerAnimated:YES];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

@end
