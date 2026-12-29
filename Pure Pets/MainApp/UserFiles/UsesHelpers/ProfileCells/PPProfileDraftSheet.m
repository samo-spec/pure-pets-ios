#import "PPProfileDraftSheet.h"
#import "PPProfilePortraitViews.h"
#import <IQKeyboardManager/IQKeyboardManager.h>
#import <Pure_Pets-Swift.h>

static CGFloat PPProfileFittingHeight(UIView *view, CGFloat width)
{
    CGSize size = [view systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                    withHorizontalFittingPriority:UILayoutPriorityRequired
                          verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    return ceil(size.height);
}

@implementation PPProfileDraftSheet {
    NSString *_primaryTitle;
    dispatch_block_t _primaryAction;
    UIStackView *_column;
    UIScrollView *_scroll;
    UIButton *_pinnedDone;
    CGSize _lastViewport;
    BOOL _finishing;
}

- (instancetype)initWithTitle:(NSString *)title primaryTitle:(NSString *)primaryTitle
                       action:(dispatch_block_t)action
{
    if ((self = [super initWithNibName:nil bundle:nil])) {
        self.title = title;
        _primaryTitle = [primaryTitle copy];
        _primaryAction = [action copy];
        _body = PPPortraitStack(@[], UILayoutConstraintAxisVertical, 14);
        self.modalPresentationStyle = UIModalPresentationPageSheet;
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.ppElevatedSurface;
    self.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    UILabel *heading = PPPortraitLabel(21, YES, UIFontTextStyleTitle2);
    heading.text = self.title;
    heading.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    close.tintColor = UIColor.ppTextPrimary;
    close.backgroundColor = UIColor.tertiarySystemFillColor;
    close.layer.cornerRadius = 22;
    close.accessibilityLabel = kLang(@"Close");
    [close.widthAnchor constraintEqualToConstant:44].active = YES;
    [close.heightAnchor constraintEqualToConstant:44].active = YES;
    [close addTarget:self action:@selector(closeSheet) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *header = PPPortraitStack(@[heading, close], UILayoutConstraintAxisHorizontal, 12);
    UIButton *primary = PPPortraitPrimaryButton(_primaryTitle);
    primary.accessibilityIdentifier = self.initialInput ? @"profile.edit.done" : @"profile.review.save";
    [primary addTarget:self action:@selector(confirm) forControlEvents:UIControlEventTouchUpInside];
    _column = PPPortraitStack(@[header, self.body], UILayoutConstraintAxisVertical, 18);
    if (self.initialInput) {
        // UIKit tracks the keyboard for this sheet, including interactive dismissal.
        IQKeyboardManager *manager = IQKeyboardManager.sharedManager;
        [manager.disabledToolbarClasses addObject:PPProfileDraftSheet.class];
        [manager.disabledDistanceHandlingClasses addObject:PPProfileDraftSheet.class];
        _pinnedDone = primary;
    } else {
        [_column addArrangedSubview:primary];
    }
    if (self.undoAction && !_pinnedDone) {
        UIButton *undo = [UIButton buttonWithType:UIButtonTypeSystem];
        [undo setTitle:kLang(@"profile_portrait_undo") forState:UIControlStateNormal];
        [undo setImage:[UIImage systemImageNamed:Language.isRTL ? @"arrow.uturn.right" : @"arrow.uturn.left"]
              forState:UIControlStateNormal];
        undo.tintColor = UIColor.ppTextPrimary;
        undo.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[GM boldFontWithSize:17]];
        undo.titleLabel.adjustsFontForContentSizeCategory = YES;
        undo.titleLabel.numberOfLines = 0;
        undo.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
        [undo.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [undo addTarget:self action:@selector(undo) forControlEvents:UIControlEventTouchUpInside];
        [_column setCustomSpacing:6 afterView:primary];
        [_column addArrangedSubview:undo];
    }

    _scroll = [UIScrollView new];
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_scroll];
    [_scroll addSubview:_column];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    UILayoutGuide *content = _scroll.contentLayoutGuide;
    NSLayoutYAxisAnchor *scrollBottom = self.view.keyboardLayoutGuide.topAnchor;
    if (_pinnedDone) {
        [self.view addSubview:_pinnedDone];
        [NSLayoutConstraint activateConstraints:@[
            [_pinnedDone.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],
            [_pinnedDone.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20],
            [_pinnedDone.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor constant:-16]
        ]];
        scrollBottom = _pinnedDone.topAnchor;
    }
    [NSLayoutConstraint activateConstraints:@[
        [_scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:scrollBottom],
        [_scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_column.topAnchor constraintEqualToAnchor:content.topAnchor constant:22],
        [_column.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-18],
        [_column.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
        [_column.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],
        [_column.widthAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.widthAnchor constant:-40]
    ]];

}

- (void)presentFrom:(UIViewController *)presenter
{
    [self loadViewIfNeeded];
    UISheetPresentationController *sheet = self.sheetPresentationController;
    sheet.prefersGrabberVisible = YES;
    sheet.preferredCornerRadius = 28;
    UISheetPresentationControllerDetent *large = UISheetPresentationControllerDetent.largeDetent;
    if (UIContentSizeCategoryIsAccessibilityCategory(presenter.traitCollection.preferredContentSizeCategory)) {
        sheet.detents = @[large];
    } else if (@available(iOS 16.0, *)) {
        CGFloat width = MAX(240, MIN(540, CGRectGetWidth(presenter.view.bounds)) - 40);
        CGFloat desired = PPProfileFittingHeight(_column, width) + 48;
        if (_pinnedDone) {
            // Keep the compact detent large enough for the action outside the scroll view.
            desired += _column.spacing + PPProfileFittingHeight(_pinnedDone, width);
        }
        UISheetPresentationControllerDetent *compact = [UISheetPresentationControllerDetent customDetentWithIdentifier:@"profile.content"
            resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> context) {
                return MIN(context.maximumDetentValue * 0.9, desired);
            }];
        sheet.detents = @[compact, large];
        sheet.selectedDetentIdentifier = compact.identifier;
    } else {
        sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, large];
    }
    [presenter presentViewController:self animated:!UIAccessibilityIsReduceMotionEnabled() completion:nil];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self.initialInput becomeFirstResponder];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    if (CGSizeEqualToSize(_lastViewport, _scroll.bounds.size)) return;
    _lastViewport = _scroll.bounds.size;
    if (self.initialInput.isFirstResponder) {
        CGRect frame = [self.initialInput convertRect:self.initialInput.bounds toView:_scroll];
        [_scroll scrollRectToVisible:CGRectInset(frame, 0, -8) animated:NO];
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous
{
    [super traitCollectionDidChange:previous];
    if (self.viewIfLoaded.window && ![previous.preferredContentSizeCategory isEqual:self.traitCollection.preferredContentSizeCategory]) {
        self.sheetPresentationController.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
    }
}

- (void)finishWithAction:(dispatch_block_t)action
{
    if (_finishing) return;
    _finishing = YES;
    [self.view endEditing:YES];
    [self dismissViewControllerAnimated:!UIAccessibilityIsReduceMotionEnabled() completion:action];
}

- (void)closeSheet { [self finishWithAction:nil]; }
- (void)confirm
{
    if (self.canConfirm && !self.canConfirm()) {
        self.sheetPresentationController.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
        return;
    }
    [self finishWithAction:_primaryAction];
}
- (void)undo { [self finishWithAction:self.undoAction]; }

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    if (textField.markedTextRange) return YES;
    [self confirm];
    return NO;
}

- (BOOL)accessibilityPerformEscape
{
    [self closeSheet];
    return YES;
}

- (void)addChange:(NSString *)title before:(NSString *)before after:(NSString *)after edit:(dispatch_block_t)edit
{
    UILabel *oldValue = PPPortraitLabel(17, NO, UIFontTextStyleBody);
    oldValue.text = before;
    UILabel *newValue = PPPortraitLabel(17, YES, UIFontTextStyleBody);
    newValue.text = after;
    BOOL stack = UIContentSizeCategoryIsAccessibilityCategory(UITraitCollection.currentTraitCollection.preferredContentSizeCategory) ||
        oldValue.intrinsicContentSize.width + newValue.intrinsicContentSize.width > 192;
    UIImageView *arrow = PPPortraitSymbol(stack ? @"arrow.down" : (Language.isRTL ? @"chevron.left" : @"chevron.right"),
                                          13, UIColor.ppTextSecondary);
    UIStackView *values = PPPortraitStack(@[oldValue, arrow, newValue],
                                          stack ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal, stack ? 4 : 10);
    if (stack) {
        [arrow.heightAnchor constraintEqualToConstant:15].active = YES;
        [arrow setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        arrow.contentMode = Language.isRTL ? UIViewContentModeRight : UIViewContentModeLeft;
    } else {
        [values addArrangedSubview:[UIView new]];
    }
    [self addReviewControl:title values:values before:before after:after edit:edit];
}

- (void)addPhotoFrom:(UIImageView *)before to:(UIImage *)after edit:(dispatch_block_t)edit
{
    UIImageView *draft = [[UIImageView alloc] initWithImage:after];
    for (UIImageView *image in @[before, draft]) {
        image.contentMode = UIViewContentModeScaleAspectFill;
        image.layer.cornerRadius = 23;
        image.clipsToBounds = YES;
        [image.widthAnchor constraintEqualToConstant:46].active = YES;
        [image.heightAnchor constraintEqualToConstant:46].active = YES;
    }
    UIImageView *arrow = PPPortraitSymbol(Language.isRTL ? @"chevron.left" : @"chevron.right", 13, UIColor.ppTextSecondary);
    UIStackView *values = PPPortraitStack(@[before, arrow, draft, [UIView new]], UILayoutConstraintAxisHorizontal, 12);
    [self addReviewControl:kLang(@"profile_portrait_photo") values:values
                    before:kLang(@"profile_portrait_current_photo") after:kLang(@"profile_portrait_new_photo") edit:edit];
}

- (void)addReviewControl:(NSString *)title values:(UIView *)values before:(NSString *)before
                   after:(NSString *)after edit:(dispatch_block_t)edit
{
    UIControl *button = [UIControl new];
    button.isAccessibilityElement = YES;
    button.accessibilityTraits = UIAccessibilityTraitButton;
    button.accessibilityLabel = title;
    button.accessibilityValue = [NSString stringWithFormat:kLang(@"profile_portrait_from_to"), before, after];
    UILabel *caption = PPPortraitLabel(15, NO, UIFontTextStyleSubheadline);
    caption.text = title;
    UIStackView *group = PPPortraitStack(@[caption, values], UILayoutConstraintAxisVertical, 4);
    UIStackView *line = PPPortraitStack(@[group, PPPortraitSymbol(@"pencil", 19, UIColor.ppTextPrimary)],
                                         UILayoutConstraintAxisHorizontal, 12);
    line.userInteractionEnabled = NO;
    [button addSubview:line];
    [NSLayoutConstraint activateConstraints:@[
        [line.topAnchor constraintEqualToAnchor:button.topAnchor constant:4],
        [line.bottomAnchor constraintEqualToAnchor:button.bottomAnchor constant:-4],
        [line.leadingAnchor constraintEqualToAnchor:button.leadingAnchor],
        [line.trailingAnchor constraintEqualToAnchor:button.trailingAnchor],
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:44]
    ]];
    __weak typeof(self) weakSelf = self;
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        [weakSelf finishWithAction:edit];
    }] forControlEvents:UIControlEventTouchUpInside];
    [self.body addArrangedSubview:button];
}

@end
