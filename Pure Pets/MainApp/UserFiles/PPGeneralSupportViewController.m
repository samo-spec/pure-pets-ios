// PPGeneralSupportViewController.m — preparation only. Chat owns Send and history.
#import "PPGeneralSupportViewController.h"
#import "ChManager.h"
#import "CompanyLocationVC.h"
#import "Language.h"
#import "OrderHistoryViewController.h"
#import "PPDesignTokens.h"
#import "PPFunc.h"
#import "PPHUD.h"
#import "PPNovaChatViewController.h"
#import "PPOverlayCoordinator.h"
#import "GM.h"
#import <Pure_Pets-Swift.h>
#import "UIViewController+PPNavBar.h"
@import FirebaseAuth;

static UIFont *PPSupportFont(CGFloat size, UIFontTextStyle style, BOOL bold) {
    UIFont *face = bold ? [GM boldFontWithSize:size] : [GM MidFontWithSize:size];
    return [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:face ?: [UIFont systemFontOfSize:size]];
}

@interface PPGeneralSupportViewController () <UITextViewDelegate>
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) UITextView *question;
@property (nonatomic, strong) UILabel *placeholder;
@property (nonatomic, strong) UILabel *notice;
@property (nonatomic, strong) UIButton *topicButton;
@property (nonatomic, strong) UIButton *teamButton;
@property (nonatomic, strong) UIButton *puraButton;
@property (nonatomic, strong) UIButton *orders;
@property (nonatomic, strong) UIButton *contact;
@property (nonatomic, copy) NSString *topic;
@property (nonatomic, copy) NSString *owner;
@property (nonatomic, strong, nullable) FIRAuthStateDidChangeListenerHandle authHandle;
@property (nonatomic) NSUInteger generation;
@property (nonatomic) BOOL opening;
@property (nonatomic) CGSize lastViewportSize;
@end

@implementation PPGeneralSupportViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.view.tintColor = UIColor.ppAccentText;
    self.title = kLang(@"support_hub_title");
    self.topic = @"general";
    self.owner = [FIRAuth auth].currentUser.uid ?: @"";

    self.scroll = [UIScrollView new];
    self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.scroll.alwaysBounceVertical = YES;
    self.scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    self.scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:self.scroll];
    self.stack = [UIStackView new];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = PPSpaceSM;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:self.stack];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    UILayoutGuide *content = self.scroll.contentLayoutGuide;
    UILayoutGuide *frame = self.scroll.frameLayoutGuide;
    NSLayoutConstraint *fill = [self.stack.widthAnchor constraintEqualToAnchor:frame.widthAnchor constant:-2 * PPScreenMargin];
    fill.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [self.scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [self.scroll.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor],
        [self.scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [self.scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [content.widthAnchor constraintEqualToAnchor:frame.widthAnchor],
        [self.stack.topAnchor constraintEqualToAnchor:content.topAnchor constant:PPSpaceXL],
        [self.stack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-PPSpaceXXL],
        [self.stack.centerXAnchor constraintEqualToAnchor:frame.centerXAnchor],
        [self.stack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
        [self.stack.widthAnchor constraintLessThanOrEqualToAnchor:frame.widthAnchor constant:-2 * PPScreenMargin],
        fill
    ]];

    UILabel *heading = [self label:kLang(@"support_hub_heading")];
    heading.font = PPSupportFont(PPFontLargeTitle, UIFontTextStyleLargeTitle, YES);
    heading.textColor = UIColor.labelColor;
    heading.accessibilityTraits |= UIAccessibilityTraitHeader;
    [self.stack addArrangedSubview:heading];
    UILabel *intro = [self label:kLang(@"support_hub_intro")];
    [self.stack addArrangedSubview:intro];
    [self.stack setCustomSpacing:PPSpaceLG afterView:intro];
    UIStackView *editor = [UIStackView new];
    editor.axis = UILayoutConstraintAxisVertical;
    editor.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    editor.layer.cornerRadius = PPCornerCard;
    editor.layer.cornerCurve = kCACornerCurveContinuous;
    editor.layoutMarginsRelativeArrangement = YES;
    editor.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(PPSpaceXS, PPSpaceBase, PPSpaceBase, PPSpaceBase);
    [self.stack addArrangedSubview:editor];
    [self.stack setCustomSpacing:PPSpaceLG afterView:editor];

    self.topicButton = [self action:@"" identifier:@"support.topic" selector:NULL];
    self.topicButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    self.topicButton.showsMenuAsPrimaryAction = YES;
    [self updateTopic];
    [editor addArrangedSubview:self.topicButton];
    [editor addArrangedSubview:[self divider]];
    self.question = [UITextView new];
    self.question.delegate = self;
    self.question.font = PPSupportFont(PPFontBody, UIFontTextStyleBody, NO);
    self.question.adjustsFontForContentSizeCategory = YES;
    self.question.textColor = UIColor.labelColor;
    self.question.backgroundColor = UIColor.clearColor;
    self.question.textContainerInset = UIEdgeInsetsMake(PPSpaceMD, 0, PPSpaceSM, 0);
    self.question.textContainer.lineFragmentPadding = 0;
    self.question.accessibilityIdentifier = @"support.question";
    self.question.accessibilityLabel = kLang(@"support_hub_question");
    self.question.accessibilityHint = kLang(@"support_hub_notice");
    self.placeholder = [self label:kLang(@"support_hub_question")];
    self.placeholder.font = self.question.font;
    self.placeholder.isAccessibilityElement = NO;
    self.placeholder.userInteractionEnabled = NO;
    self.placeholder.translatesAutoresizingMaskIntoConstraints = NO;
    [self.question addSubview:self.placeholder];
    [editor addArrangedSubview:self.question];
    // A scrolling text view has no intrinsic height. Grow with the placeholder
    // at accessibility sizes, with a definite preferred height on other sizes.
    NSLayoutConstraint *preferredHeight = [self.question.heightAnchor constraintEqualToConstant:112];
    preferredHeight.priority = UILayoutPriorityDefaultLow - 1;
    preferredHeight.active = YES;
    [NSLayoutConstraint activateConstraints:@[
        [self.question.heightAnchor constraintGreaterThanOrEqualToConstant:112],
        [self.question.heightAnchor constraintGreaterThanOrEqualToAnchor:self.placeholder.heightAnchor constant:PPSpaceXL],
        [self.placeholder.topAnchor constraintEqualToAnchor:self.question.frameLayoutGuide.topAnchor constant:PPSpaceMD],
        [self.placeholder.leadingAnchor constraintEqualToAnchor:self.question.frameLayoutGuide.leadingAnchor],
        [self.placeholder.trailingAnchor constraintEqualToAnchor:self.question.frameLayoutGuide.trailingAnchor]
    ]];
    UIToolbar *toolbar = [UIToolbar new];
    toolbar.items = @[[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],
                      [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(endTyping)]];
    [toolbar sizeToFit];
    self.question.inputAccessoryView = toolbar;

    self.teamButton = [self action:kLang(@"support_hub_team") identifier:@"support.team" selector:@selector(openTeam)];
    self.teamButton.backgroundColor = GM.appPrimaryColor;
    self.teamButton.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.teamButton.layer.cornerRadius = PPCornerMedium;
    self.teamButton.layer.cornerCurve = kCACornerCurveContinuous;
    [self.teamButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [self.teamButton setTitleColor:[UIColor.whiteColor colorWithAlphaComponent:0.75] forState:UIControlStateHighlighted];
    self.puraButton = [self action:kLang(@"support_hub_pura") identifier:@"support.pura" selector:@selector(openPura)];
    self.puraButton.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.notice = [self label:kLang(@"support_hub_notice")];
    self.notice.textAlignment = NSTextAlignmentCenter;
    self.orders = [self action:kLang(@"support_hub_orders") identifier:@"support.orders" selector:@selector(openOrders)];
    self.contact = [self action:kLang(@"support_hub_contact") identifier:@"support.contact" selector:@selector(openContact)];
    for (UIButton *row in @[self.orders, self.contact]) {
        row.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
        [row setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
    }
    for (UIView *item in @[self.teamButton, self.puraButton, self.notice, [self divider], self.orders, [self divider], self.contact]) {
        [self.stack addArrangedSubview:item];
    }
    [self.stack setCustomSpacing:PPSpaceXL afterView:self.notice];
    __weak typeof(self) weakSelf = self;
    self.authHandle = [[FIRAuth auth] addAuthStateDidChangeListener:^(FIRAuth *auth, FIRUser *user) {
        [weakSelf synchronizeOwner:user.uid ?: @""];
    }];
}

- (void)dealloc {
    if (_authHandle) [[FIRAuth auth] removeAuthStateDidChangeListener:_authHandle];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:NO animated:animated];
    [self pp_navBarApplyBase:PPNavBarBaseLayoutAuto button:nil title:kLang(@"support_hub_title") showBack:YES];
    [self synchronizeOwner:[FIRAuth auth].currentUser.uid ?: @""];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (self.opening && (self.isMovingFromParentViewController || self.navigationController.isBeingDismissed)) {
        self.generation++;
        [self setBusy:NO];
    }
}

- (UILabel *)label:(NSString *)text {
    UILabel *label = [UILabel new];
    label.numberOfLines = 0;
    label.text = text;
    label.font = PPSupportFont(PPFontCallout, UIFontTextStyleCallout, NO);
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = UIColor.secondaryLabelColor;
    return label;
}

- (UIView *)divider {
    UIView *line = [UIView new];
    line.backgroundColor = UIColor.separatorColor;
    [line.heightAnchor constraintEqualToConstant:1.0 / MAX(self.traitCollection.displayScale, 1.0)].active = YES;
    return line;
}

- (UIButton *)action:(NSString *)title identifier:(NSString *)identifier selector:(SEL)selector {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.accessibilityIdentifier = identifier;
    button.titleLabel.font = PPSupportFont(PPFontTitle3, UIFontTextStyleHeadline, YES);
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    [button setTitle:title forState:UIControlStateNormal];
    button.contentEdgeInsets = UIEdgeInsetsMake(PPSpaceSM, PPSpaceSM, PPSpaceSM, PPSpaceSM);
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG].active = YES;
    if (selector) [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)updateTopic {
    NSArray *codes = @[@"general", @"account", @"app", @"feedback"];
    NSArray *titles = @[kLang(@"support_hub_general"), kLang(@"support_hub_account"),
                        kLang(@"support_hub_app"), kLang(@"support_hub_feedback")];
    NSMutableArray *actions = [NSMutableArray array];
    __weak typeof(self) weakSelf = self;
    for (NSUInteger index = 0; index < codes.count; index++) {
        NSString *code = codes[index];
        UIAction *option = [UIAction actionWithTitle:titles[index] image:nil identifier:nil handler:^(__unused UIAction *action) {
            weakSelf.topic = code;
            [weakSelf updateTopic];
        }];
        if ([self.topic isEqualToString:code]) {
            option.state = UIMenuElementStateOn;
            [self.topicButton setTitle:[NSString stringWithFormat:kLang(@"support_hub_topic"), titles[index]] forState:UIControlStateNormal];
        }
        [actions addObject:option];
    }
    self.topicButton.menu = [UIMenu menuWithChildren:actions];
    [self.topicButton setImage:[UIImage systemImageNamed:@"chevron.down"] forState:UIControlStateNormal];
}

- (void)endTyping { [self.view endEditing:YES]; }

- (void)revealCaret {
    UITextPosition *position = self.question.selectedTextRange.end;
    if (!position || !self.question.isFirstResponder) return;
    CGRect caret = [self.question caretRectForPosition:position];
    if (!CGRectIsNull(caret) && !CGRectIsInfinite(caret)) {
        CGRect target = [self.question convertRect:caret toView:self.scroll];
        [self.scroll scrollRectToVisible:CGRectInset(target, -PPSpaceSM, -PPSpaceBase) animated:NO];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize size = self.scroll.bounds.size;
    if (!CGSizeEqualToSize(size, self.lastViewportSize)) {
        self.lastViewportSize = size;
        [self revealCaret];
    }
}

- (void)textViewDidBeginEditing:(UITextView *)textView { [self revealCaret]; }
- (void)textViewDidChangeSelection:(UITextView *)textView { [self revealCaret]; }

- (void)textViewDidChange:(UITextView *)textView {
    self.placeholder.hidden = textView.text.length > 0;
    BOOL over = textView.text.length > 4000;
    self.notice.text = over ? kLang(@"chat_message_too_long") : kLang(@"support_hub_notice");
    self.notice.textColor = over ? UIColor.systemRedColor : UIColor.secondaryLabelColor;
}

- (void)synchronizeOwner:(NSString *)uid {
    if ([self.owner isEqualToString:uid]) return;
    self.generation++;
    self.owner = uid;
    self.question.text = @"";
    self.topic = @"general";
    [self updateTopic];
    [self setBusy:NO];
    [self textViewDidChange:self.question];
}

- (BOOL)ready {
    if (self.opening || ![PPOverlayCoordinator pp_canPresentFrom:self]) return NO;
    [self endTyping];
    [self synchronizeOwner:[FIRAuth auth].currentUser.uid ?: @""];
    if (![PPFunc PPUserCheck] || !self.owner.length) return NO;
    if (self.question.text.length > 4000) {
        [PPHUD showError:kLang(@"chat_message_too_long")];
        [self.question becomeFirstResponder];
        return NO;
    }
    return YES;
}

- (void)setBusy:(BOOL)busy {
    self.opening = busy;
    self.question.editable = !busy;
    for (UIButton *button in @[self.topicButton, self.teamButton, self.puraButton, self.orders, self.contact]) button.enabled = !busy;
    NSString *title = busy ? kLang(@"support_hub_opening") : kLang(@"support_hub_team");
    [self.teamButton setTitle:title forState:UIControlStateNormal];
    if (busy) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, title);
}

- (void)openTeam {
    if (![self ready]) return;
    [self setBusy:YES];
    self.generation++;
    NSUInteger token = self.generation;
    __weak typeof(self) weakSelf = self;
    [[ChManager sharedManager] openSupportChatFromController:self initialInquiryDraft:self.question.text
        generalTopic:self.topic canPresent:^BOOL{
            __strong typeof(weakSelf) hub = weakSelf;
            // The pending full-screen chat can temporarily detach the hub's view.
            return hub && hub.generation == token && hub.opening &&
                [hub.owner isEqualToString:[FIRAuth auth].currentUser.uid] &&
                hub.navigationController.topViewController == hub &&
                !hub.isMovingFromParentViewController && !hub.navigationController.isBeingDismissed;
        } completion:^(BOOL presented) {
            __strong typeof(weakSelf) hub = weakSelf;
            if (!hub || hub.generation != token) return;
            [hub setBusy:NO];
            if (presented) {
                hub.question.text = @"";
                [hub textViewDidChange:hub.question];
            }
        }];
}

- (void)openPura {
    if (![self ready]) return;
    self.generation++;
    NSUInteger token = self.generation;
    __weak typeof(self) weakSelf = self;
    [PPNovaChatViewController presentNovaFromViewController:self initialDraft:self.question.text
        supportReview:^(NSString *question) {
            __strong typeof(weakSelf) hub = weakSelf;
            if (!hub || token != hub.generation || ![hub.owner isEqualToString:[FIRAuth auth].currentUser.uid] ||
                hub.navigationController.topViewController != hub) return;
            hub.question.text = question;
            [hub textViewDidChange:hub.question];
            hub.notice.text = kLang(@"support_hub_review_hint");
            [hub.scroll setContentOffset:CGPointZero animated:NO];
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, hub.question);
        }];
}

- (void)openOrders {
    if (!self.opening && [PPFunc PPUserCheck]) {
        [self.navigationController pushViewController:[OrderHistoryViewController new] animated:YES];
    }
}

- (void)openContact {
    if (!self.opening) [self.navigationController pushViewController:[CompanyLocationVC new] animated:YES];
}
@end
